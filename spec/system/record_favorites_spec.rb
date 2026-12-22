require "rails_helper"

RSpec.describe "記録のお気に入り操作", type: :system do
  let(:companion) { create(:companion) }
  let!(:user) do
    create(
      :user,
      nickname: "七海",
      personality_type: companion.personality_type,
      companion: companion,
      onboarding_completed_at: Time.current
    )
  end
  let!(:record) do
    create(
      :reflection,
      user: user,
      companion: companion,
      status: :completed,
      completed_at: Time.current,
      title: "話を聞いてほしかった気持ち",
      insight: "決める前に相談してほしかったことが見えてきた。"
    )
  end

  [ 1280, 375 ].each do |width|
    context "#{width}px幅" do
      before do
        page.current_window.resize_to(width, 900)

        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: "test123"
        click_button "ログイン"

        expect(page).to have_current_path(home_path)
      end

      after do
        page.execute_script(<<~JS)
          if (window.favoriteOriginalFetch) {
            window.fetch = window.favoriteOriginalFetch
            delete window.favoriteOriginalFetch
          }
          delete window.releaseFavoriteRequest
        JS
        page.current_window.resize_to(1280, 900)
      end

      it "一覧・詳細で部分更新し、キーボードのフォーカスを維持する" do
        [ records_path, record_path(record) ].each do |path|
          visit path

          # 全体が描画し直された場合には消える目印で、部分更新を確認する
          page.execute_script(
            "document.querySelector('h1').dataset.favoriteTest = 'retained'"
          )

          find(".favorite-button").send_keys(:enter)

          expect(page).to have_css(
            ".favorite-button[aria-pressed='true']:focus svg.favorite-star"
          )
          expect(page).to have_css(
            "[role='status']",
            text: "お気に入りに登録しました。"
          )
          expect(record.reload.favorite).to be true
          expect(page).to have_current_path(path)
          expect(page).to have_css(
            "h1[data-favorite-test='retained']"
          )

          find(".favorite-button").send_keys(:enter)

          expect(page).to have_css(
            ".favorite-button[aria-pressed='false']:focus svg.favorite-star"
          )
          expect(page).to have_css(
            "[role='status']",
            text: "お気に入りを解除しました。"
          )
          expect(record.reload.favorite).to be false
          expect(page).to have_current_path(path)
          expect(page).to have_css(
            "h1[data-favorite-test='retained']"
          )
          expect(
            page.evaluate_script(
              "document.documentElement.scrollWidth <= innerWidth"
            )
          ).to be true
        end
      end

      it "通信失敗を案内し、状態を切り替えず再操作できる" do
        visit records_path

        # お気に入りの送信だけを失敗させ、通常のページ取得には影響させない
        page.execute_script(<<~JS)
          window.favoriteOriginalFetch = window.fetch
          window.fetch = function(input, ...options) {
            const url = new URL(
              input instanceof Request ? input.url : input,
              location.href
            )

            if (url.pathname.endsWith("/favorite")) {
              return Promise.reject(new TypeError("Simulated network failure"))
            }

            return window.favoriteOriginalFetch.call(this, input, ...options)
          }
        JS

        find(".favorite-button").send_keys(:enter)

        expect(page).to have_css(
          "[role='alert']",
          text: "更新結果を確認できませんでした。"
        )
        expect(page).to have_css(
          ".favorite-button[aria-pressed='false']:focus:not(:disabled)"
        )
        expect(record.reload.favorite).to be false
        expect(page).to have_no_css("[role='status']")
        expect(page).to have_current_path(records_path)

        page.execute_script(
          "window.fetch = window.favoriteOriginalFetch"
        )

        find(".favorite-button").send_keys(:enter)

        expect(page).to have_css(
          ".favorite-button[aria-pressed='true']:focus"
        )
        expect(page).to have_no_css(
          "[role='alert']",
          text: "更新結果を確認できませんでした。"
        )
        expect(record.reload.favorite).to be true
      end

      it "待機中に移動したフォーカスをボタンへ戻さない" do
        visit records_path

        # 応答タイミングを制御し、待機中のフォーカス移動を再現する
        page.execute_script(<<~JS)
          window.favoriteOriginalFetch = window.fetch
          window.fetch = function(input, ...options) {
            const url = new URL(
              input instanceof Request ? input.url : input,
              location.href
            )

            if (url.pathname.endsWith("/favorite")) {
              return new Promise((resolve, reject) => {
                window.releaseFavoriteRequest = () => {
                  window.favoriteOriginalFetch.call(this, input, ...options)
                    .then(resolve, reject)
                }
              })
            }

            return window.favoriteOriginalFetch.call(this, input, ...options)
          }
        JS

        find(".favorite-button").send_keys(:enter)
        expect(page).to have_css(".favorite-button:disabled")

        page.execute_script(
          "document.querySelector('.brand').focus()"
        )
        expect(page).to have_css(".brand:focus")

        page.execute_script("window.releaseFavoriteRequest()")

        expect(page).to have_css(
          ".favorite-button[aria-pressed='true']"
        )
        expect(page).to have_css(".brand:focus")
        expect(record.reload.favorite).to be true
      end

      it "タブで絞り込み、解除したカードを消して次・前・タブへフォーカスを移す" do
        record.update!(favorite: true)
        attributes = {
          user: user, companion: companion, status: :completed, favorite: true,
          title: "別の日の振り返り", insight: "その日の気持ちを整理した。"
        }
        middle = create(:reflection, **attributes, completed_at: record.completed_at - 1.minute)
        last = create(:reflection, **attributes, completed_at: record.completed_at - 2.minutes)
        ordinary = create(:reflection, **attributes, favorite: false,
                                                   completed_at: record.completed_at - 3.minutes)
        original_count = Reflection.count

        visit records_path
        expect(page).to have_css(".record-tab[aria-current='page']", text: "すべて")
        expect(page).to have_css(".record-card", count: 4)
        find(".record-tab", text: "お気に入り", exact_text: true).click

        expect(page).to have_current_path(favorites_records_path)
        expect(page).to have_css(".record-tab[aria-current='page']", text: "お気に入り")
        expect(page).to have_css(".record-card", count: 3)
        expect(page).to have_no_css("#card_reflection_#{ordinary.id}")
        page.execute_script("document.querySelector('h1').dataset.favoriteTest = 'retained'")

        find("#card_reflection_#{middle.id} .favorite-button").send_keys(:enter)
        expect(page).to have_no_css("#card_reflection_#{middle.id}")
        expect(page).to have_css("#card_reflection_#{last.id} .favorite-button:focus")
        expect(page).to have_css(".record-card", count: 2)
        expect(page).to have_no_text("お気に入りはまだありません。")

        find("#card_reflection_#{last.id} .favorite-button").send_keys(:enter)
        expect(page).to have_no_css("#card_reflection_#{last.id}")
        expect(page).to have_css("#card_reflection_#{record.id} .favorite-button:focus")

        find("#card_reflection_#{record.id} .favorite-button").send_keys(:enter)
        expect(page).to have_no_css(".record-card")
        expect(page).to have_css("#favorites-empty-state", text: "お気に入りはまだありません。")
        expect(page).to have_no_css("#record-order")
        expect(page).to have_css(".record-tab[aria-current='page']:focus", text: "お気に入り")
        expect(page).to have_css("h1[data-favorite-test='retained']")
        expect(page).to have_current_path(favorites_records_path)
        expect(Reflection.count).to eq(original_count)
        expect([ record, middle, last ].map { |item| item.reload.favorite }).to eq([ false, false, false ])
        expect(page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")).to be true

        click_link "すべての記録を見る"
        expect(page).to have_current_path(records_path)
        expect(page).to have_css(".record-card", count: 4)
      end

      it "お気に入り一覧の保存失敗ではカードを残し、再試行で最後の1件を解除できる" do
        record.update!(favorite: true)
        visit favorites_records_path
        # 表示後に保存失敗の条件を作り、返されたフォームで再試行できるか確認する
        original_text = record.initial_text
        record.update_column(:initial_text, "")

        find(".favorite-button").send_keys(:enter)

        expect(page).to have_css("[role='alert']", text: "お気に入りの更新に失敗しました。")
        expect(page).to have_css("#card_reflection_#{record.id} .favorite-button[aria-pressed='true']:focus")
        expect(page).to have_no_text("お気に入りはまだありません。")
        expect(record.reload.favorite).to be true

        record.update!(initial_text: original_text)
        find(".favorite-button").send_keys(:enter)

        expect(page).to have_no_css(".record-card")
        expect(page).to have_css("#favorites-empty-state", text: "お気に入りはまだありません。")
        expect(page).to have_css(".record-tab[aria-current='page']:focus")
        expect(record.reload.favorite).to be false
        expect(page).to have_current_path(favorites_records_path)
      end
    end
  end
end
