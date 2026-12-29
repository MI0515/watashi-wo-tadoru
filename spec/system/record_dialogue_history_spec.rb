require "rails_helper"

RSpec.describe "保存済み記録の対話履歴を読む操作", type: :system do
  let(:companion) { create(:companion) }
  let!(:user) do
    create(:user, nickname: "七海", personality_type: companion.personality_type,
           companion: companion, onboarding_completed_at: Time.current)
  end
  let!(:record) do
    create(:reflection, user: user, companion: companion, status: :completed,
           completed_at: Time.current, title: "会話のあとに残った気持ち",
           insight: "話を聞いてほしかった。", initial_text: "気になったこと。\n" + "長い入力" * 70)
  end

  before do
    expect(OpenaiClient).not_to receive(:new)
  end

  def visit_history_at(width)
    page.current_window.resize_to(width, 1000)
    visit new_user_session_path
    fill_in "メールアドレス", with: user.email
    fill_in "パスワード", with: "test123"
    click_button "ログイン"
    expect(page).to have_current_path(home_path)
    visit record_path(record)
    expect(page).to have_css("details.record-dialogue > summary", text: "当時の対話を見る")
  end

  def expect_history_fits
    dimensions = page.evaluate_script(<<~JS)
      (() => {
        const history = document.querySelector('.record-dialogue');
        const summary = history.querySelector('summary').getBoundingClientRect();
        const boxes = [history, ...history.querySelectorAll('.record-dialogue-bubble')]
          .map(element => element.getBoundingClientRect());
        return {
          fits: boxes.every(box => box.left >= 0 && box.right <= innerWidth),
          summaryHeight: summary.height,
          overflow: document.documentElement.scrollWidth > innerWidth
        };
      })()
    JS
    expect(dimensions["fits"]).to be true
    expect(dimensions["summaryHeight"]).to be >= 44
    expect(dimensions["overflow"]).to be false
  end

  [ 1280, 375 ].each do |width|
    it "#{width}pxでキーボードで開閉でき、履歴を順番に読み返してもデータは変わらない" do
      create(:reflection_message, reflection: record, role: :user,
             position: 2, content: "自分の話も聞いてほしかった。")
      create(:reflection_message, reflection: record, position: 1,
             content: "会話を振り返ると、何が気になった？\n" + "a" * 180)
      record_snapshot = record.reload.attributes
      messages = record.reflection_messages.order(:position).map(&:attributes)
      counts = [ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]
      visit_history_at(width)

      expect(page).to have_no_css(".record-dialogue-bubble")
      find(".record-dialogue > summary").send_keys(:enter)

      expect(page).to have_css(".record-dialogue[open]")
      expect(page.all(".record-dialogue-bubble").map(&:text)).to eq([
        record.initial_text,
        record.reflection_messages.find_by!(position: 1).content,
        "自分の話も聞いてほしかった。"
      ])
      within(".record-dialogue") do
        expect(page).to have_no_css("form, input, textarea, button, a")
        expect(page).to have_css("img.record-dialogue-avatar")
      end
      expect_history_fits

      find(".record-dialogue > summary").send_keys(:enter)
      expect(page).to have_no_css(".record-dialogue[open]")
      expect(page).to have_no_css(".record-dialogue-bubble")
      expect(page).to have_current_path(record_path(record))
      expect(record.reload.attributes).to eq(record_snapshot)
      expect(record.reflection_messages.order(:position).map(&:attributes)).to eq(messages)
      expect([ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]).to eq(counts)
    end

    it "#{width}pxで履歴がない場合も折りたたみを開いて案内と最初の入力を読める" do
      visit_history_at(width)

      find(".record-dialogue > summary").click

      expect(page).to have_css(".record-dialogue[open]")
      expect(page).to have_css(".record-dialogue-empty",
                               text: "この記録には、最初の入力以降の対話履歴が保存されていません。")
      expect(page).to have_css(".record-dialogue-bubble", count: 1)
      expect(find(".record-dialogue-bubble").text).to eq(record.initial_text)
      expect_history_fits
    end
  end
end
