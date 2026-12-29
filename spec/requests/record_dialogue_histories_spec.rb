require "rails_helper"

RSpec.describe "保存済み記録の対話履歴", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(:user, nickname: "七海", personality_type: companion.personality_type,
           companion: companion, onboarding_completed_at: Time.current)
  end
  let(:record) do
    create(:reflection, user: user, companion: companion, status: :completed,
           completed_at: Time.current, title: "会話のあとに残った気持ち",
           insight: "自分の話も聞いてほしかった。")
  end

  before do
    expect(OpenaiClient).not_to receive(:new)
    # 詳細エラー画面にはテストのソースも載るため、本番相当の404応答で確認する
    allow(Rails.application).to receive(:env_config).and_return(
      Rails.application.env_config.merge("action_dispatch.show_detailed_exceptions" => false)
    )
    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  def history
    response.parsed_body.at_css("details.record-dialogue")
  end

  it "最初の入力を先頭に、作成順や日時ではなく発言順で表示する" do
    last = create(:reflection_message, reflection: record, role: :assistant,
                  position: 3, content: "話を聞いてほしかったんだね。",
                  created_at: 3.hours.ago)
    first = create(:reflection_message, reflection: record, role: :assistant,
                   position: 1, content: "自分の話はできた？",
                   created_at: 1.hour.ago)
    middle = create(:reflection_message, reflection: record, role: :user,
                    position: 2, content: "あまり話せなかった。",
                    created_at: 2.hours.ago)

    get record_path(record)

    expect(response).to have_http_status(:ok)
    expect(history.at_css("summary").text).to eq("当時の対話を見る")
    expect(history["open"]).to be_nil
    expect(history.css(".record-dialogue-bubble").map(&:text)).to eq([
      record.initial_text, first.content, middle.content, last.content
    ])
    expect(history.css(".record-dialogue-speaker").map(&:text)).to eq([
      "あなた（最初の入力）", "ミツメイト", "あなた", "ミツメイト"
    ])
    expect(history.css(".record-dialogue-message").map { |node| node["class"] }).to eq([
      "record-dialogue-message is-user", "record-dialogue-message is-assistant",
      "record-dialogue-message is-user", "record-dialogue-message is-assistant"
    ])
    expect(history.at_css(".record-dialogue-empty")).to be_nil
  end

  it "最初の入力と各発言の日時を日本時間で表示する" do
    record.update!(created_at: Time.iso8601("2026-01-02T23:30:00Z"))
    message = create(:reflection_message, reflection: record,
                     created_at: Time.iso8601("2026-01-02T23:31:00Z"))

    get record_path(record)

    times = history.css("time")
    expect(times.map(&:text)).to eq([ "2026/1/3 08:30", "2026/1/3 08:31" ])
    expect(times.map { |node| Time.iso8601(node["datetime"]) }).to eq([
      record.created_at, message.created_at
    ])
  end

  it "現在のミツメイトを変更しても、履歴には記録当時のアイコンを表示する" do
    create(:reflection_message, reflection: record)
    replacement = create(:companion, personality_type: companion.personality_type,
                         appearance_type: :female,
                         sd_image_path: "companions/intp-female-sd.png",
                         full_image_path: "companions/intp-female-full.png")
    user.update!(companion: replacement)

    get record_path(record)

    expect(history.css(".record-dialogue-avatar").length).to eq(1)
    expect(history.at_css(".record-dialogue-avatar")["src"]).to include("nt-animal-icon")
    expect(history.at_css(".record-dialogue-avatar")["src"]).not_to include("intp-female-icon")
  end

  it "発言が保存されていない場合も、最初の入力と履歴がない案内を表示する" do
    get record_path(record)

    expect(response).to have_http_status(:ok)
    expect(history.css(".record-dialogue-bubble").map(&:text)).to eq([ record.initial_text ])
    expect(history.at_css(".record-dialogue-empty").text).to include(
      "この記録には、最初の入力以降の対話履歴が保存されていません。"
    )
  end

  it "入力と返信のHTMLを要素として出力せず、改行を含む本文を保持する" do
    record.update!(initial_text: "<script>alert(1)</script>\n最初の入力")
    reply = create(:reflection_message, reflection: record,
                   content: '<img src=x onerror="alert(1)">改行' + "\n" + "を含む返信")

    get record_path(record)

    expect(history.css(".record-dialogue-bubble").map(&:text)).to eq([
      record.initial_text, reply.content
    ])
    expect(history.css(".record-dialogue-bubble script, .record-dialogue-bubble img")).to be_empty
  end

  it "閲覧しても記録・発言・利用履歴を変更せず、対話操作を表示しない" do
    create(:reflection_message, reflection: record)
    create(:api_usage_log, reflection: record, user: user)
    record_snapshot = record.reload.attributes
    message_snapshot = record.reflection_messages.order(:position).map(&:attributes)
    log_snapshot = user.api_usage_logs.order(:id).map(&:attributes)
    counts = [ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]
    start_count = AiUsagePolicy.new(user: user).daily_start_count

    2.times do
      get record_path(record)

      expect(response).to have_http_status(:ok)
      expect(history.css("form, input, textarea, button, a")).to be_empty
    end

    expect(record.reload.attributes).to eq(record_snapshot)
    expect(record.reflection_messages.order(:position).map(&:attributes)).to eq(message_snapshot)
    expect(user.api_usage_logs.order(:id).map(&:attributes)).to eq(log_snapshot)
    expect([ Reflection.count, ReflectionMessage.count, ApiUsageLog.count ]).to eq(counts)
    expect(AiUsagePolicy.new(user: user).daily_start_count).to eq(start_count)
  end

  it "見本アカウントでも保存済みの対話履歴を閲覧できる" do
    create(:reflection_message, reflection: record, content: "見本の返信")
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID").and_return(user.id.to_s)

    get record_path(record)

    expect(response).to have_http_status(:ok)
    expect(history.css(".record-dialogue-bubble").map(&:text)).to eq([
      record.initial_text, "見本の返信"
    ])
    expect(history.css("form, input, textarea, button, a")).to be_empty
  end

  it "他人の記録の対話履歴を閲覧できない" do
    record.update!(user: create(:user))
    create(:reflection_message, reflection: record, content: "他人の非公開の返信")

    get record_path(record)

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("他人の非公開の返信")
    expect(history).to be_nil
  end

  it "本人の記録でも未完了なら、この画面から履歴を閲覧できない" do
    record.update!(status: :in_progress, completed_at: nil)
    create(:reflection_message, reflection: record, content: "未完了の返信")

    get record_path(record)

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("未完了の返信")
    expect(history).to be_nil
  end

  it "ログアウト後は履歴を含む記録詳細へアクセスできない" do
    create(:reflection_message, reflection: record, content: "ログインが必要な返信")
    delete destroy_user_session_path

    get record_path(record)

    expect(response).to redirect_to(new_user_session_path)
    expect(response.body).not_to include("ログインが必要な返信")
  end

  it "初期設定が未完了なら履歴を表示せず、初期設定へ案内する" do
    create(:reflection_message, reflection: record, content: "初期設定後に見る返信")
    user.update!(nickname: nil)

    get record_path(record)

    expect(response).to redirect_to(edit_onboarding_nickname_path)
    expect(response.body).not_to include("初期設定後に見る返信")
  end

  it "AI機能が停止中でも保存済みの履歴を閲覧できる" do
    create(:reflection_message, reflection: record, content: "保存済みの返信")
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("AI_ENABLED", "true").and_return("false")

    get record_path(record)

    expect(response).to have_http_status(:ok)
    expect(history.text).to include("保存済みの返信")
  end
end
