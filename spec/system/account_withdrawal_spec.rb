require "rails_helper"

RSpec.describe "画面からの退会", type: :system do
  let(:companion) { create(:companion) }
  let!(:user) do
    create(:user, nickname: "七海", companion: companion,
                  personality_type: companion.personality_type,
                  onboarding_completed_at: Time.current)
  end
  let!(:record) { create(:reflection, user: user, companion: companion) }

  [ 1280, 375 ].each do |width|
    context "#{width}px幅" do
      before do
        page.current_window.resize_to(width, 900)
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: "test123"
        click_button "ログイン"
        expect(page).to have_current_path(home_path)
        visit settings_path
        click_link "退会手続きへ"
        expect(page).to have_current_path(settings_withdrawal_path)
        expect(page).to have_css("#withdrawal-title", text: "退会の確認")
      end

      after do
        page.current_window.resize_to(1280, 900)
      end

      it "注意事項を確認してキャンセルすると、データを変更せず設定へ戻る" do
        original_user = user.reload.attributes
        original_record = record.attributes
        expect(page).to have_css(".withdrawal-warning", text: "復元できません。")
        expect(page).to have_css(".withdrawal-warning", text: "API利用履歴")
        expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be true

        click_link "キャンセルして設定へ戻る"

        expect(page).to have_current_path(settings_path)
        expect(user.reload.attributes).to eq(original_user)
        expect(record.reload.attributes).to eq(original_record)
      end

      it "本人確認失敗後に再入力して退会でき、退会後は記録の閲覧と再ログインができない" do
        email = user.email
        fill_in "現在のパスワード", with: "wrong-password"
        click_button "退会する"

        expect(page).to have_css("[role='alert']", text: "現在のパスワードが正しくありません。")
        expect(find_field("現在のパスワード").value).to be_empty
        expect(page).to have_button("退会する", disabled: false)
        expect(User.exists?(user.id)).to be true
        expect(Reflection.exists?(record.id)).to be true
        expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be true

        fill_in "現在のパスワード", with: "test123"
        click_button "退会する"

        expect(page).to have_current_path(root_path)
        expect(page).to have_css("[role='status']", text: "退会が完了しました。")
        expect(page).to have_link("ログイン", href: new_user_session_path)
        expect(User.exists?(user.id)).to be false
        expect(Reflection.exists?(record.id)).to be false

        visit records_path
        expect(page).to have_current_path(new_user_session_path)
        fill_in "メールアドレス", with: email
        fill_in "パスワード", with: "test123"
        click_button "ログイン"

        expect(page).to have_css("[role='alert']", text: "メールアドレスまたはパスワードが正しくありません。")
        visit home_path
        expect(page).to have_current_path(new_user_session_path)
      end

      it "AI処理中のエラーを確認してキャンセルでき、アカウントと生成状態が残る" do
        record.update!(ai_response_status: :processing, ai_response_started_at: Time.current)
        fill_in "現在のパスワード", with: "test123"
        click_button "退会する"

        expect(page).to have_css("[role='alert']", text: "AIの処理中は退会できません。")
        expect(find_field("現在のパスワード").value).to be_empty
        expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be true
        expect(User.exists?(user.id)).to be true
        expect(record.reload).to be_ai_response_processing

        click_link "キャンセルして設定へ戻る"
        expect(page).to have_current_path(settings_path)
      end
    end
  end
end
