require "rails_helper"

RSpec.describe "ホームから途中の振り返りへ戻る操作", type: :system do
  let(:companion) { create(:companion) }
  let!(:user) do
    create(:user, nickname: "七海", personality_type: companion.personality_type,
           companion: companion, onboarding_completed_at: Time.current)
  end

  before do
    expect(OpenaiClient).not_to receive(:new)
  end

  def sign_in_at(width)
    page.current_window.resize_to(width, 1000)
    visit new_user_session_path
    fill_in "メールアドレス", with: user.email
    fill_in "パスワード", with: "test123"
    click_button "ログイン"
    expect(page).to have_current_path(home_path)
  end

  def expect_resume_fits
    expect(page).to have_css(".reflection-resume", text: "途中の振り返り")
    dimensions = page.evaluate_script(<<~JS)
      (() => {
        const frame = document.querySelector('.reflection-resume').getBoundingClientRect();
        const button = document.querySelector('.reflection-resume a').getBoundingClientRect();
        return {left: frame.left, right: frame.right, viewport: innerWidth,
                buttonHeight: button.height, overflow: document.documentElement.scrollWidth > innerWidth};
      })()
    JS
    expect(dimensions["left"]).to be >= 0
    expect(dimensions["right"]).to be <= dimensions["viewport"]
    expect(dimensions["buttonHeight"]).to be >= 44
    expect(dimensions["overflow"]).to be false
  end

  [ 1280, 375 ].each do |width|
    it "#{width}pxで対話へ戻り、最初の入力と会話を読み返せる" do
      reflection = create(:reflection, user: user, companion: companion,
                          initial_text: "気持ちを整理したい。" * 12)
      reply = create(:reflection_message, reflection: reflection)
      sign_in_at(width)
      expect_resume_fits
      expect(page).to have_link("振り返りを始める")
      expect(page).to have_link("記録を見る")
      expect(find(".resume-initial").text.length).to eq(80)

      find(".reflection-resume a").send_keys(:enter)

      expect(page).to have_current_path(reflection_path(reflection))
      expect(page).to have_css(".bubble.initial-text", text: reflection.initial_text)
      expect(page).to have_css(".message.assistant .bubble", text: reply.content)
      expect(page).to have_field("ミツメイトへの返答")
    end

    it "#{width}pxで生成済みまとめへ戻って保存すると、再開枠が消える" do
      reflection = create(:reflection, user: user, companion: companion,
                          title: "会話のあとに残った気持ち", insight: "自分の話も聞いてほしかった。")
      snapshot = reflection.attributes
      sign_in_at(width)
      expect_resume_fits

      within(".reflection-resume") { click_link "まとめを確認する" }

      expect(page).to have_current_path(reflection_summary_path(reflection))
      expect(page).to have_css(".summary-title", text: reflection.title)
      expect(page).to have_content(reflection.insight)
      expect(reflection.reload.attributes).to eq(snapshot)
      fill_in "自分の言葉で残しておきたいこと（任意）", with: "また読み返したい。"
      click_button "保存してホームへ"

      expect(page).to have_current_path(home_path)
      expect(page).to have_no_css(".reflection-resume")
      expect(reflection.reload).to be_completed
      expect(reflection.personal_note).to eq("また読み返したい。")
    end
  end
end
