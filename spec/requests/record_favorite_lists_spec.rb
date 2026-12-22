require "rails_helper"

RSpec.describe "お気に入り一覧", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(:user, nickname: "七海", personality_type: companion.personality_type,
                  companion: companion)
  end
  let(:record_attributes) do
    {
      user: user, companion: companion, status: :completed,
      completed_at: Time.zone.local(2026, 12, 23, 12, 0),
      title: "話を聞いてほしかった気持ち", insight: "相談してほしかった。",
      favorite: true
    }
  end
  let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before do
    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  it "本人の保存済みのお気に入りだけを保存日時とIDの新しい順に表示する" do
    older = create(:reflection, **record_attributes,
                               completed_at: record_attributes[:completed_at] - 1.day)
    newer = create(:reflection, **record_attributes)
    same_time = create(:reflection, **record_attributes)
    create(:reflection, **record_attributes, favorite: false)
    create(:reflection, **record_attributes, user: create(:user))
    create(:reflection, **record_attributes, status: :in_progress, completed_at: nil)

    get favorites_records_path

    expect(response).to have_http_status(:ok)
    document = response.parsed_body
    expect(document.css(".record-item").map { |link| link["href"] }).to eq([
      record_path(same_time), record_path(newer), record_path(older)
    ])
    expect(document.at_css(".record-tab[aria-current='page']")["href"])
      .to eq(favorites_records_path)
    expect(document.at_css("h1").text).to eq("お気に入り")
    expect(document.css("input[name='favorites_only']").map { |input| input["value"] })
      .to eq([ "1", "1", "1" ])
  end

  it "すべての一覧ではお気に入り以外も表示し、すべてのタブを選択する" do
    favorite = create(:reflection, **record_attributes)
    other = create(:reflection, **record_attributes, favorite: false)

    get records_path

    document = response.parsed_body
    expect(document.css(".record-item").map { |link| link["href"] })
      .to eq([ record_path(other), record_path(favorite) ])
    expect(document.at_css(".record-tab[aria-current='page']")["href"])
      .to eq(records_path)
    expect(document.css("input[name='favorites_only']")).to be_empty
  end

  it "お気に入りがなければ専用の案内からすべての記録へ戻れる" do
    create(:reflection, **record_attributes, favorite: false)

    get favorites_records_path

    expect(response.body).to include("お気に入りはまだありません。")
    expect(response.body).not_to include("保存した記録はまだありません。")
    expect(response.parsed_body.css(".record-card")).to be_empty
    expect(response.parsed_body.at_css(".records-empty a")["href"]).to eq(records_path)
  end

  it "未ログインではお気に入り一覧を表示しない" do
    delete destroy_user_session_path

    get favorites_records_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "初期設定が未完了ならお気に入り一覧を表示しない" do
    user.update!(companion: nil)

    get favorites_records_path

    expect(response).to redirect_to(edit_onboarding_companion_path)
  end

  it "見本アカウントは一覧を閲覧できるが星ボタンは表示しない" do
    record = create(:reflection, **record_attributes)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID").and_return(user.id.to_s)

    get favorites_records_path

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".record-item")["href"]).to eq(record_path(record))
    expect(response.parsed_body.css(".favorite-button")).to be_empty
  end

  it "ほかにお気に入りが残る場合は解除したカードだけを消す応答を返す" do
    record = create(:reflection, **record_attributes)
    remaining = create(:reflection, **record_attributes)

    expect {
      delete record_favorite_path(record), params: { favorites_only: "1" },
                                           headers: stream_headers
    }.not_to change(Reflection, :count)

    expect(response).to have_http_status(:ok)
    expect(record.reload.favorite).to be false
    expect(remaining.reload.favorite).to be true
    document = Nokogiri::HTML.fragment(response.body)
    expect(document.css("turbo-stream").map { |stream| [ stream["action"], stream["target"] ] })
      .to eq([ [ "remove", "card_reflection_#{record.id}" ] ])
  end

  it "最後の1件を解除するとき、他人の記録や対話中の記録を残件数に含めない" do
    record = create(:reflection, **record_attributes)
    create(:reflection, **record_attributes, user: create(:user))
    create(:reflection, **record_attributes, status: :in_progress, completed_at: nil)

    delete record_favorite_path(record), params: { favorites_only: "1" },
                                         headers: stream_headers

    expect(response).to have_http_status(:ok)
    expect(record.reload.favorite).to be false
    document = Nokogiri::HTML.fragment(response.body)
    expect(document.css("turbo-stream").map { |stream| [ stream["action"], stream["target"] ] })
      .to eq([
        [ "remove", "card_reflection_#{record.id}" ],
        [ "remove", "record-order" ],
        [ "replace", "favorites-empty-state" ]
      ])
    expect(document.at_css("#favorites-empty-state").text)
      .to include("お気に入りはまだありません。")
  end

  it "保存失敗時はカードを消さず、再試行に必要な一覧情報を引き継ぐ" do
    record = create(:reflection, **record_attributes)
    # 保存時の検証失敗を再現し、エラー応答でも解除済みに見せないことを確認する
    record.update_column(:initial_text, "")

    delete record_favorite_path(record), params: { favorites_only: "1" },
                                         headers: stream_headers

    expect(response).to have_http_status(:unprocessable_content)
    expect(record.reload.favorite).to be true
    document = Nokogiri::HTML.fragment(response.body)
    expect(document.css("turbo-stream[action='remove']")).to be_empty
    expect(document.at_css(".favorite-button")["aria-pressed"]).to eq("true")
    expect(document.at_css("input[name='favorites_only']")["value"]).to eq("1")
    expect(document.at_css("[role='alert']:not([hidden])").text)
      .to include("お気に入りの更新に失敗しました。")
  end

  it "HTMLの応答でも解除後はお気に入り一覧へ戻る" do
    record = create(:reflection, **record_attributes)

    delete record_favorite_path(record), params: { favorites_only: "1" }

    expect(record.reload.favorite).to be false
    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(favorites_records_path)
  end
end
