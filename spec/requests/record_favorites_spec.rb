require "rails_helper"

RSpec.describe "記録のお気に入り", type: :request do
  let(:companion) { create(:companion) }
  let(:user) do
    create(
      :user,
      nickname: "七海",
      personality_type: companion.personality_type,
      companion: companion
    )
  end

  before do
    post user_session_path, params: {
      user: { email: user.email, password: "test123" }
    }
  end

  {
    post: [ true, "お気に入りに登録しました。" ],
    delete: [ false, "お気に入りを解除しました。" ]
  }.each do |method, (favorite, message)|
    context "#{method.to_s.upcase}による更新" do
      let!(:record) do
        create(
          :reflection,
          user: user,
          companion: companion,
          status: :completed,
          completed_at: Time.current,
          title: "話を聞いてほしかった気持ち",
          insight: "相談してほしかったことが見えてきた。",
          favorite: !favorite
        )
      end

      it "本人の保存済み記録を更新し、詳細へ戻る" do
        public_send(method, record_favorite_path(record))

        expect(record.reload.favorite).to eq(favorite)
        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(record_path(record))
        expect(flash[:notice]).to eq(message)
      end

      it "同じ操作を繰り返しても状態が逆転しない" do
        2.times do
          public_send(method, record_favorite_path(record))

          expect(response).to have_http_status(:see_other)
          expect(record.reload.favorite).to eq(favorite)
        end
      end

      it "Turbo Streamsで対象のボタンと成功メッセージを返す" do
        public_send(
          method,
          record_favorite_path(record),
          headers: { "Accept" => "text/vnd.turbo-stream.html" }
        )

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("text/vnd.turbo-stream.html")
        expect(record.reload.favorite).to eq(favorite)

        document = Nokogiri::HTML.fragment(response.body)
        stream = document.at_css(
          "turbo-stream[action='replace'][target='favorite_reflection_#{record.id}']"
        )

        expect(stream).to be_present
        expect(stream.at_css(".favorite-button")["aria-pressed"])
          .to eq(favorite.to_s)
        expect(stream.at_css("[role='status']").text).to include(message)
        expect(stream.at_css("[role='alert']:not([hidden])")).to be_nil
      end

      it "保存に失敗した場合は以前の状態とエラーを返す" do
        # 更新時のバリデーション失敗を再現するため、検証を省略して不正な値を保存する
        record.update_column(:initial_text, "")

        expect {
          public_send(
            method,
            record_favorite_path(record),
            headers: { "Accept" => "text/vnd.turbo-stream.html" }
          )
        }.not_to change { record.reload.favorite }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.media_type).to eq("text/vnd.turbo-stream.html")

        document = Nokogiri::HTML.fragment(response.body)
        stream = document.at_css(
          "turbo-stream[action='replace'][target='favorite_reflection_#{record.id}']"
        )

        expect(stream).to be_present
        expect(stream.at_css(".favorite-button")["aria-pressed"])
          .to eq((!favorite).to_s)
        expect(stream.at_css("[role='alert']:not([hidden])").text)
          .to include("お気に入りの更新に失敗しました。")
        expect(stream.at_css("[role='status']")).to be_nil
      end

      it "他人の記録は更新できない" do
        record.update!(user: create(:user))

        expect {
          public_send(method, record_favorite_path(record))
        }.not_to change { record.reload.favorite }

        expect(response).to have_http_status(:not_found)
      end

      it "対話中の振り返りは更新できない" do
        record.update!(status: :in_progress, completed_at: nil)

        expect {
          public_send(method, record_favorite_path(record))
        }.not_to change { record.reload.favorite }

        expect(response).to have_http_status(:not_found)
      end

      it "未ログインでは更新できない" do
        delete destroy_user_session_path

        expect {
          public_send(method, record_favorite_path(record))
        }.not_to change { record.reload.favorite }

        expect(response).to redirect_to(new_user_session_path)
      end

      it "初期設定が未完了なら更新できない" do
        user.update!(companion: nil)

        expect {
          public_send(method, record_favorite_path(record))
        }.not_to change { record.reload.favorite }

        expect(response).to redirect_to(edit_onboarding_companion_path)
      end

      it "見本アカウントでは更新できない" do
        allow(ENV).to receive(:[]).and_call_original
        allow(ENV).to receive(:[]).with("DEMO_USER_ID")
                                .and_return(user.id.to_s)

        expect {
          public_send(method, record_favorite_path(record))
        }.not_to change { record.reload.favorite }

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(home_path)
        expect(flash[:alert]).to include(
          "見本アカウントではこの操作はできません。"
        )
      end
    end
  end
end
