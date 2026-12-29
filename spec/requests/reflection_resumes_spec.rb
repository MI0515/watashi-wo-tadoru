require "rails_helper"

RSpec.describe "ホームからの振り返り再開", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(:user, nickname: "七海", honorific: "さん",
           personality_type: companion.personality_type, companion: companion,
           onboarding_completed_at: Time.current)
  end

  before do
    expect(OpenaiClient).not_to receive(:new)
    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  def create_pending(**attributes)
    create(:reflection, user: user, companion: companion, **attributes)
  end

  def resume_frame
    response.parsed_body.at_css(".reflection-resume")
  end

  def fill_messages(reflection, count)
    count.times do |index|
      create(:reflection_message, reflection: reflection,
             role: index.even? ? :assistant : :user, position: index + 1)
    end
  end

  it "作成日時ではなく更新日時で、本人の最新1件を選ぶ" do
    create_pending(initial_text: "新しく作成した記録",
                   created_at: 2.days.ago, updated_at: 2.days.ago)
    latest = create_pending(initial_text: "以前作成して最近更新した記録",
                            created_at: 10.days.ago, updated_at: 1.day.ago)

    get home_path

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css(".reflection-resume").length).to eq(1)
    expect(resume_frame.at_css("a")["href"]).to eq(reflection_path(latest))
    expect(resume_frame.text).to include(latest.initial_text)
    expect(resume_frame.text).not_to include("新しく作成した記録")
  end

  it "更新日時が同じ場合はIDの大きい記録を選ぶ" do
    timestamp = 1.day.ago.change(usec: 0)
    create_pending(updated_at: timestamp)
    latest = create_pending(updated_at: timestamp)

    get home_path

    expect(resume_frame.at_css("a")["href"]).to eq(reflection_path(latest))
  end

  it "更新日時が新しくても他人の記録と保存完了した記録を除外する" do
    own = create_pending(updated_at: 2.days.ago)
    create_pending(status: :completed, initial_text: "完了した記録", updated_at: Time.current)
    create(:reflection, user: create(:user), companion: companion,
           initial_text: "他人の記録", updated_at: Time.current)

    get home_path

    expect(resume_frame.at_css("a")["href"]).to eq(reflection_path(own))
    expect(resume_frame.text).not_to include("完了した記録", "他人の記録")
  end

  it "未完了記録がなければ枠を表示せず、既存の導線を維持する" do
    create_pending(status: :completed)

    get home_path

    expect(resume_frame).to be_nil
    expect(response.parsed_body.at_css('a[href="' + new_reflection_path + '"]')).to be_present
    expect(response.parsed_body.at_css('a[href="' + records_path + '"]')).to be_present
  end

  it "見本アカウントでは未完了記録があっても再開枠を表示しない" do
    create_pending
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID").and_return(user.id.to_s)

    get home_path

    expect(response).to have_http_status(:ok)
    expect(resume_frame).to be_nil
    expect(response.parsed_body.at_css('a[href="' + records_path + '"]')).to be_present
  end

  it "未ログインの場合はログイン画面へ転送する" do
    create_pending
    delete destroy_user_session_path

    get home_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "初期設定が未完了なら先に初期設定へ案内する" do
    create_pending
    user.update!(nickname: nil)

    get home_path

    expect(response).to redirect_to(edit_onboarding_nickname_path)
  end

  it "日付が変わった記録も対象にし、更新日時を日本時間で表示する" do
    create_pending(updated_at: Time.iso8601("2026-01-02T23:30:00Z"))

    get home_path

    time = resume_frame.at_css("time")
    expect(time.text).to eq("2026年1月3日 08:30")
    expect(Time.iso8601(time["datetime"])).to eq(Time.iso8601("2026-01-02T23:30:00Z"))
  end

  it "最初の入力を省略し、入力内のHTMLを実行可能な要素として出力しない" do
    original = "<script>alert(1)</script>" + "気持ちを整理したい。" * 12
    reflection = create_pending(initial_text: original)

    get home_path

    content = resume_frame.at_css(".resume-initial")
    expect(content.text.length).to eq(80)
    expect(content.text).to end_with("...")
    expect(content.text).to include("<script>")
    expect(content.at_css("script")).to be_nil
    expect(reflection.reload.initial_text).to eq(original)
  end

  it "当時のミツメイトを案内し、ホームの現在のキャラクターは変更しない" do
    old_type = create(:personality_type, code: "INFJ", group_code: "NF")
    old_companion = create(:companion, personality_type: old_type,
                           sd_image_path: "companions/nf-animal-sd.png",
                           full_image_path: "companions/nf-animal-full.png")
    create_pending(companion: old_companion)

    get home_path

    expect(resume_frame.at_css(".resume-companion").text).to include("INFJ・動物")
    expect(response.parsed_body.at_css(".sd-mate")["src"]).to include("nt-animal-sd")
  end

  [
    [ "対話途中", :idle, 1, false, :dialogue, "振り返りを再開する", "composer" ],
    [ "初回返信の生成中", :processing, 0, false, :dialogue, "返答の状態を確認する", "返答を考えています" ],
    [ "初回返信の生成失敗", :failed, 0, false, :dialogue, "振り返りを再開する", "もう一度返答を受け取る" ],
    [ "最後の返信の生成中", :processing, 6, false, :dialogue, "返答の状態を確認する", "返答を考えています" ],
    [ "最後の返信の生成失敗", :failed, 6, false, :dialogue, "振り返りを再開する", "もう一度返答を受け取る" ],
    [ "対話終了", :idle, 7, false, :summary, "まとめを確認する", "まとめる" ],
    [ "まとめ生成中", :processing, 7, false, :summary, "まとめの状態を確認する", "まとめています" ],
    [ "まとめ生成失敗", :failed, 7, false, :summary, "まとめを確認する", "もう一度まとめる" ],
    [ "まとめ生成済み", :idle, 7, true, :summary, "まとめを確認する", "今回見えてきたこと" ]
  ].each do |state, status, message_count, summary, destination, label, content|
    it "#{state}から正しい画面を開き、API通信や記録の変更を行わない" do
      reflection = create_pending(ai_response_status: status)
      fill_messages(reflection, message_count)
      reflection.update!(title: "振り返りのまとめ", insight: "話を聞いてほしかった。") if summary
      snapshot = reflection.reload.attributes
      messages = reflection.reflection_messages.order(:position).map(&:attributes)
      counts = [ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]

      get home_path

      link = resume_frame.at_css("a")
      expected_path = destination == :summary ? reflection_summary_path(reflection) : reflection_path(reflection)
      expect(link.text).to eq(label)
      expect(link["href"]).to eq(expected_path)

      get link["href"]

      expect(response).to have_http_status(:ok)
      if content == "composer"
        expect(response.parsed_body.at_css("form.composer")).to be_present
      else
        expect(response.body).to include(content)
      end
      expect(reflection.reload.attributes).to eq(snapshot)
      expect(reflection.reflection_messages.order(:position).map(&:attributes)).to eq(messages)
      expect([ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]).to eq(counts)
    end
  end

  it "AI停止中でも保存済みの対話を開ける" do
    reflection = create_pending
    fill_messages(reflection, 1)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("AI_ENABLED", "true").and_return("false")

    get home_path
    get resume_frame.at_css("a")["href"]

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".bubble.initial-text").text).to eq(reflection.initial_text)
  end

  it "1日の開始回数の上限でも、既存の対話を開くだけなら利用回数は増えない" do
    reflection = create_pending
    fill_messages(reflection, 1)
    3.times { create(:api_usage_log, reflection: reflection, user: user) }
    expect(AiUsagePolicy.new(user: user)).to be_start_limit_reached

    get home_path
    get resume_frame.at_css("a")["href"]

    expect(response).to have_http_status(:ok)
    expect(AiUsagePolicy.new(user: user).daily_start_count).to eq(3)
    expect(reflection.api_usage_logs.count).to eq(3)
  end
end
