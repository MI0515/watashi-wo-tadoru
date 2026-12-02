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
