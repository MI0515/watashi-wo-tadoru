require "rails_helper"

RSpec.describe "ミツメイト選択の縮尺", type: :system do
  let!(:type) { create(:personality_type, code: "ISTJ", group_code: "SJ") }
  let!(:companions) do
    %w[male female animal].map do |appearance|
      prefix = appearance == "animal" ? "sj-animal" : "istj-#{appearance}"
      create(:companion, personality_type: type, appearance_type: appearance,
             full_image_path: "companions/#{prefix}-full.png")
    end
  end
  let!(:entp_companions) do
    type = create(:personality_type, code: "ENTP", group_code: "NT")
    %w[male female animal].map do |appearance|
      prefix = appearance == "animal" ? "nt-animal" : "entp-#{appearance}"
      create(:companion, personality_type: type, appearance_type: appearance,
             full_image_path: "companions/#{prefix}-full.png")
    end
  end
  let!(:user) { create(:user, nickname: "検証", personality_type: type, companion: companions.first) }

  [ 1280, 375 ].each do |width|
    [ :onboarding, :settings ].each do |screen|
      it "#{width}pxの#{screen}で足元と身長差を保ち、選択できる" do
        page.current_window.resize_to(width, 1000)
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: "test123"
        click_button "ログイン"
        expect(page).to have_current_path(home_path)
        path = screen == :settings ? edit_settings_companion_path : edit_onboarding_companion_path
        visit path
        expect(page).to have_css(".companion-choices:not([hidden]) .companion-portrait", count: 3)

        dimensions = page.evaluate_script(<<~JS)
          Array.from(document.querySelectorAll('.companion-choices:not([hidden]) .visual')).map(el => {
            const portrait = el.querySelector('.companion-portrait').getBoundingClientRect();
            const stage = el.getBoundingClientRect();
            return { height: portrait.height, bottomGap: stage.bottom - portrait.bottom, width: portrait.width, stageWidth: stage.width };
          });
        JS
        expect(dimensions[0]["height"] / dimensions[1]["height"]).to be_within(0.01).of(135.fdiv(165))
        dimensions.each do |size|
          expect(size["bottomGap"]).to be_within(1).of(0)
          expect(size["width"]).to be <= size["stageWidth"]
        end
        choose "ISTJ・女の子", allow_label_click: true
        expect(page).to have_css('[data-companion-selection-target="selected"]', text: "ISTJ・女の子")
        page.save_screenshot(Rails.root.join("tmp/capybara/companion-scale-#{screen}-#{width}.png"))
        select "ENTP", from: "ミツメイトの16タイプ"
        expect(page).to have_css('.companion-choices:not([hidden]) img[src*="entp-male-full"]')
        choose "ENTP・男の子", allow_label_click: true
        expect(page).to have_css('[data-companion-selection-target="selected"]', text: "ENTP・男の子")
        page.save_screenshot(Rails.root.join("tmp/capybara/companion-scale-entp-#{screen}-#{width}.png"))
      end
    end
  end
end
