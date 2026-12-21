require "rails_helper"

RSpec.describe "TOPページ", type: :request do
  it "未ログインでアクセスでき、サービス名が表示される" do
    # ブラウザ操作をせず、TOPへのGETリクエストを送る
    get root_path

    # 正常な応答と、サービス名が返ることを確認する
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("わたしを辿る")
  end
end

RSpec.describe "公開ミツメイト紹介", type: :request do
  it "TOPに指定の9体と紹介ページへのリンクを表示する" do
    get root_path

    labels = response.parsed_body.css(".wtc-character-slide").map { |slide| slide["data-label"] }
    expect(labels).to eq([ "ESTP・女の子", "ENTJ・男の子", "INTP・動物", "ISTP・女の子",
                          "ISTJ・男の子", "SJ・動物", "ENTP・女の子", "ESFP・男の子", "NF・動物" ])
    expect(response.parsed_body.at_css(".wtc-all-companions")["href"]).to eq(companions_path)
    expect(response.body).not_to include("01 / 09")
    expect(response.parsed_body.at_css("#wtc-signup")["href"]).to eq(new_user_registration_path)
  end

  it "人物と動物に対応するタイプの独り言を渡し、未登録タイプでは吹き出しを出さない" do
    { "ESTP" => "SP", "INTP" => "NT", "ESFJ" => "SJ", "INFP" => "NF" }.each do |code, group|
      type = create(:personality_type, code: code, group_code: group)
      create(:monologue, personality_type: type, content: "#{code}の独り言")
    end

    get root_path

    slides = response.parsed_body.css(".wtc-character-slide").index_by { |slide| slide["data-label"] }
    { "ESTP・女の子" => "ESTP", "INTP・動物" => "INTP", "SJ・動物" => "ESFJ", "NF・動物" => "INFP" }.each do |label, code|
      expect(JSON.parse(slides.fetch(label)["data-monologue-contents-value"])).to eq([ "#{code}の独り言" ])
      expect(slides.fetch(label).at_css(".wtc-monologue").text).to include("#{code}の独り言")
    end
    expect(slides.fetch("ENTJ・男の子").at_css(".wtc-monologue")).to be_nil
  end

  it "未ログインで36画像を4グループに分けて紹介し、登録へ進める" do
    expect { get companions_path }.not_to change(User, :count)

    expect(response).to have_http_status(:ok)
    groups = response.parsed_body.css(".wtc-group")
    expect(groups.map { |group| group["data-label"] }).to eq(%w[NTグループ SPグループ NFグループ SJグループ])
    expect(groups.map { |group| group.css("figure").size }).to eq([ 9, 9, 9, 9 ])
    expect(response.parsed_body.css(".wtc-gallery-image").map { |image| image["src"] }.uniq.size).to eq(36)
    expect(response.body).to include("今後追加予定のものも含まれます")
    expect(response.parsed_body.css(".wtc-gallery-enlarge").size).to eq(36)
    istj_male = response.parsed_body.at_css('button[aria-label="ISTJ・男の子を拡大"]')
    expect(istj_male["data-caption"]).to eq("ISTJ・男の子")
    expect(response.parsed_body.at_css(".wtc-gallery-actions .wtc-button")["href"])
      .to eq(new_user_registration_path)
  end
end

RSpec.describe "規約・ポリシーの戻り先", type: :request do
  [ "/terms", "/privacy" ].each do |path|
    describe "GET #{path}" do
      it "サイト内の参照元へ戻るリンクを表示する" do
        previous_url = "http://www.example.com/settings"

        get path, headers: { "HTTP_REFERER" => previous_url }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.at_css("a.secondary")["href"])
          .to eq(previous_url)
      end

      it "参照元がない場合はTOPへ戻るリンクを表示する" do
        get path

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.at_css("a.secondary")["href"])
          .to eq(root_path)
      end

      it "参照元が外部サイトの場合はTOPへ戻るリンクを表示する" do
        get path, headers: { "HTTP_REFERER" => "https://example.org/" }

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.at_css("a.secondary")["href"])
          .to eq(root_path)
      end
    end
  end
end
