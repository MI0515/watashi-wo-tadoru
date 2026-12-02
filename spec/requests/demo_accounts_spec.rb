require "rails_helper"

RSpec.describe "見本アカウント", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(
      :user,
      nickname: "見本",
      honorific: "さん",
      personality_type: companion.personality_type,
      companion: companion,
      onboarding_completed_at: Time.current
    )
  end
  let(:record) do
    create(
      :reflection,
      user: user,
      companion: companion,
      status: :completed,
      completed_at: Time.current,
      title: "見本の振り返り",
      insight: "話を聞いてほしかったことが見えてきた。"
    )
  end
  let(:new_type) do
    create(:personality_type, code: "INFP", group_code: "NF")
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID").and_return(user.id.to_s)

    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  it "ホームと、保存済み記録の一覧・詳細を閲覧できる" do
    record

    get home_path
    expect(response).to have_http_status(:ok)

    get records_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(record.title)

    get record_path(record)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(record.insight)
  end

  it "自分のタイプを変更できるが、呼ばれ方は変更できない" do
    patch settings_path, params: {
      user: {
        personality_type_id: new_type.id,
        nickname: "変更した名前",
        honorific: "ちゃん"
      }
    }

    expect(response).to redirect_to(settings_path)
    expect(user.reload.personality_type).to eq(new_type)
    expect(user.nickname).to eq("見本")
    expect(user.honorific).to eq("さん")
    expect(user.companion).to eq(companion)
  end

  it "ミツメイトを変更できるが、保存済み記録のミツメイトは変わらない" do
    record
    new_companion = create(:companion, personality_type: new_type)

    patch settings_companion_path, params: {
      user: { companion_id: new_companion.id }
    }

    expect(response).to redirect_to(home_path)
    expect(user.reload.companion).to eq(new_companion)
    expect(record.reload.companion).to eq(companion)
  end

  it "対話・記録・認証情報などの更新を直接送信しても拒否する" do
    record
    original_user = user.attributes
    original_record = record.attributes

    expect(OpenaiClient).not_to receive(:new)

    requests = [
      [ :post, reflections_path ],
      [ :post, reflection_messages_path(record) ],
      [ :post, reflection_retry_path(record) ],
      [ :post, reflection_summary_path(record) ],
      [ :patch, reflection_summary_path(record) ],
      [ :delete, record_path(record) ],
      [ :patch, settings_email_path ],
      [ :patch, settings_password_path ],
      [ :put, user_registration_path ],
      [ :delete, user_registration_path ],
      [ :patch, onboarding_nickname_path ],
      [ :patch, onboarding_personality_type_path ],
      [ :patch, onboarding_companion_path ]
    ]

    params = {
      reflection: {
        initial_text: "新しく対話したい",
        personal_note: "変更したメモ"
      },
      reflection_message: { content: "追加の返答" },
      user: {
        nickname: "変更した名前",
        email: "changed@example.com",
        password: "changed123",
        password_confirmation: "changed123",
        current_password: "test123",
        personality_type_id: new_type.id,
        companion_id: companion.id
      }
    }

    expect {
      requests.each do |method, path|
        public_send(method, path, params: params)

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(home_path)
        expect(flash[:alert]).to include(
          "見本アカウントではこの操作はできません。"
        )
      end
    }.not_to change {
      [ User.count, Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]
    }

    expect(user.reload.attributes).to eq(original_user)
    expect(record.reload.attributes).to eq(original_record)
  end

  it "ログアウトでき、ログアウト後は記録を閲覧できない" do
    delete destroy_user_session_path

    expect(response).to redirect_to(root_path)

    get records_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "制限する操作を非表示にし、通常アカウントの機能と使い方を案内する" do
    get home_path

    doc = response.parsed_body
    expect(doc.at_css('a[href="' + new_reflection_path + '"]')).to be_nil
    expect(response.body).to include(
      "見本アカウントへようこそ。",
      "ご自身のアカウントでは、これらの機能も利用できます。"
    )

    get settings_path

    expect(response).to have_http_status(:ok)
    doc = response.parsed_body
    expect(doc.at_css('input[name="user[nickname]"]')).to be_nil
    expect(doc.at_css('input[name="user[honorific]"]')).to be_nil
    expect(doc.at_css('select[name="user[personality_type_id]"]')).to be_present
    expect(doc.at_css('a[href="' + edit_settings_companion_path + '"]')).to be_present
    expect(doc.at_css('a[href="' + edit_settings_email_path + '"]')).to be_nil
    expect(doc.at_css('a[href="' + edit_settings_password_path + '"]')).to be_nil
    expect(response.body).to include(
      "ご自身のアカウントでは、ニックネームや呼び方、メールアドレス、パスワードも変更できます。"
    )

    get record_path(record)

    expect(response).to have_http_status(:ok)
    doc = response.parsed_body
    expect(doc.at_css(".delete-action")).to be_nil
    expect(doc.at_css("dialog.delete-dialog")).to be_nil

    get home_path, params: { guide: "1" }

    expect(response).to have_http_status(:ok)
    doc = response.parsed_body
    expect(doc.at_css("dialog.guide-card")).to be_present
    expect(doc.at_css('button[data-action="home-guide#close"]')).to be_present
    expect(doc.at_css('form[action="' + home_guide_path + '"]')).to be_nil
  end
end
