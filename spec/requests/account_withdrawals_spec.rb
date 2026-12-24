require "rails_helper"

RSpec.describe "退会の確認と実行", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(:user, nickname: "七海", companion: companion,
                  personality_type: companion.personality_type,
                  onboarding_completed_at: Time.current)
  end
  let!(:record) { create(:reflection, user: user, companion: companion) }

  before do
    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  it "設定から確認画面へ進むリンクと、削除対象・本人確認・キャンセルを表示する" do
    get settings_path
    expect(response.parsed_body.at_css("a.withdrawal-link")["href"])
      .to eq(settings_withdrawal_path)

    get settings_withdrawal_path

    expect(response).to have_http_status(:ok)
    document = response.parsed_body
    expect(document.at_css("#withdrawal-title").text).to eq("退会の確認")
    form = document.at_css("form.settings-block")
    expect(form["action"]).to eq(user_registration_path)
    expect(form.at_css("input[name='_method']")["value"]).to eq("delete")
    expect(form.at_css("input[name='user[current_password]']")["type"]).to eq("password")
    expect(form.at_css("input[name='user[current_password]']")["value"]).to be_blank
    expect(form.at_css(".withdrawal-warning").text).to include("API利用履歴", "復元できません")
    expect(form.at_css("a.secondary")["href"]).to eq(settings_path)
  end

  it "確認画面を開いて設定へ戻ってもアカウントと記録を変更しない" do
    original_user = user.reload.attributes
    original_record = record.attributes

    get settings_withdrawal_path
    get settings_path

    expect(response).to have_http_status(:ok)
    expect(user.reload.attributes).to eq(original_user)
    expect(record.reload.attributes).to eq(original_record)
  end

  {
    "不一致" => { user: { current_password: "wrong-password" } },
    "空欄" => { user: { current_password: "" } },
    "パラメーターなし" => {}
  }.each do |label, attributes|
    it "パスワードが#{label}なら標準の退会URLへの直接送信でも削除しない" do
      expect {
        delete user_registration_path, params: attributes
      }.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
      document = response.parsed_body
      expect(document.at_css("[role='alert']").text)
        .to include("現在のパスワードが正しくありません。")
      expect(document.at_css("input[name='user[current_password]']")["value"]).to be_blank
      expect(Reflection.exists?(record.id)).to be true
      get settings_path
      expect(response).to have_http_status(:ok)
    end
  end

  it "本人確認後に退会し、TOPへ戻って認証が必要な画面と再ログインを拒否する" do
    email = user.email

    expect {
      delete user_registration_path, params: { user: { current_password: "test123" } }
    }.to change(User, :count).by(-1)

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(root_path)
    expect(flash[:notice]).to include("退会が完了しました。")
    expect(Reflection.exists?(record.id)).to be false
    follow_redirect!
    expect(response.parsed_body.at_css(".wtc-nav").text).to include("ログイン", "はじめる")

    [ home_path, settings_path, records_path, settings_withdrawal_path ].each do |path|
      get path
      expect(response).to redirect_to(new_user_session_path)
    end

    post user_session_path, params: { user: { email: email, password: "test123" } }
    expect(response.body).to include("メールアドレスまたはパスワードが正しくありません。")
    get home_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "送信された他人のIDを退会対象にせず、ログイン中の本人だけを削除する" do
    other_user = create(:user)

    delete user_registration_path, params: {
      id: other_user.id,
      user: { id: other_user.id, current_password: "test123" }
    }

    expect(response).to redirect_to(root_path)
    expect(User.exists?(user.id)).to be false
    expect(User.exists?(other_user.id)).to be true
  end

  it "未ログインでは確認画面も退会処理も利用できない" do
    delete destroy_user_session_path
    expect(AccountWithdrawal).not_to receive(:new)

    get settings_withdrawal_path
    expect(response).to redirect_to(new_user_session_path)

    expect {
      delete user_registration_path, params: { user: { current_password: "test123" } }
    }.not_to change(User, :count)
    expect(response).to redirect_to(new_user_session_path)
    expect(Reflection.exists?(record.id)).to be true
  end

  it "見本アカウントは導線を表示せず、確認画面と直接の退会要求も拒否する" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID").and_return(user.id.to_s)

    get settings_path
    expect(response.parsed_body.at_css("a.withdrawal-link")).to be_nil
    get settings_withdrawal_path
    expect(response).to redirect_to(settings_path)

    expect {
      delete user_registration_path, params: { user: { current_password: "test123" } }
    }.not_to change(User, :count)
    expect(response).to redirect_to(home_path)
    expect(flash[:alert]).to include("見本アカウントではこの操作はできません。")
    expect(Reflection.exists?(record.id)).to be true
  end

  it "ミツメイト未選択でも確認画面とエラーを表示でき、本人確認後に退会できる" do
    user.update!(nickname: nil, personality_type: nil, companion: nil,
                 onboarding_completed_at: nil)

    get settings_withdrawal_path
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".withdrawal-stage--single")).to be_present
    expect(response.parsed_body.at_css(".character")).to be_nil

    delete user_registration_path, params: { user: { current_password: "wrong-password" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css(".withdrawal-stage--single")).to be_present

    delete user_registration_path, params: { user: { current_password: "test123" } }
    expect(response).to redirect_to(root_path)
    expect(User.exists?(user.id)).to be false
  end

  it "AI処理中は理由を表示して退会を拒否し、ログイン状態を維持する" do
    record.update!(ai_response_status: :processing, ai_response_started_at: Time.current)

    delete user_registration_path, params: { user: { current_password: "test123" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css("[role='alert']").text)
      .to include("AIの処理中は退会できません。")
    expect(user.reload).to be_persisted
    expect(record.reload).to be_ai_response_processing
    get settings_path
    expect(response).to have_http_status(:ok)
  end

  [ ActiveRecord::RecordNotDestroyed, ActiveRecord::InvalidForeignKey ].each do |error_class|
    it "#{error_class.name}で削除に失敗した場合も成功扱いにせず理由を表示する" do
      # ロールバック自体はサービスのテストで確認し、ここでは失敗時の応答を確認する
      service = instance_double(AccountWithdrawal)
      allow(AccountWithdrawal).to receive(:new).with(user: user).and_return(service)
      allow(service).to receive(:call).with(current_password: "test123").and_raise(error_class)

      delete user_registration_path, params: { user: { current_password: "test123" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.at_css("[role='alert']").text)
        .to include("退会処理を完了できませんでした。")
      expect(response.parsed_body.at_css("input[name='user[current_password]']")["value"]).to be_blank
      expect(User.exists?(user.id)).to be true
      expect(Reflection.exists?(record.id)).to be true
      get settings_path
      expect(response).to have_http_status(:ok)
    end
  end

  it "標準のアカウント編集URLは独自の設定画面へ案内する" do
    get edit_user_registration_path

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(settings_path)
  end

  it "標準の更新URLを直接利用してもアカウント情報を変更しない" do
    original_user = user.reload.attributes

    [ :patch, :put ].each do |method|
      public_send(method, user_registration_path, params: {
        user: { email: "changed@example.com", current_password: "test123" }
      })

      expect(response).to redirect_to(settings_path)
      expect(user.reload.attributes).to eq(original_user)
    end
  end
end
