require "rails_helper"

RSpec.describe "登録前のミツメイト紹介", type: :system do
  it "9体を指定の順で切り替え、最後と最初を行き来できる" do
    visit root_path
    status = '[data-showcase-target="status"]'
    expect(page).to have_css(status, text: "ESTP・女の子")

    labels = [ "ENTJ・男の子", "INTP・動物", "ISTP・女の子", "ISTJ・男の子",
               "SJ・動物", "ENTP・女の子", "ESFP・男の子", "NF・動物", "ESTP・女の子" ]
    labels.each do |label|
      find('button[aria-label="次のミツメイト"]').click
      expect(page).to have_css(status, text: label)
      expect(page).to have_css('[data-showcase-target="slide"]', count: 1)
    end

    find('button[aria-label="前のミツメイト"]').click
    expect(page).to have_css(status, text: "NF・動物")
    expect(page).to have_no_text("01 / 09")
  end

  it "未登録でも一覧へ進み、グループを切り替えてTOPへ戻れる" do
    visit root_path
    click_link "すべてのミツメイトを見る →"
    expect(page).to have_current_path(companions_path)
    expect(page).to have_css(".wtc-group h2", text: "NTグループ")

    [ "SP", "NF", "SJ", "NT" ].each do |group|
      find('button[aria-label="次のグループ"]').click
      expect(page).to have_css(".wtc-group h2", text: "#{group}グループ")
      expect(page).to have_css(".wtc-gallery-character", count: 9)
    end
    find('button[aria-label="次のグループ"]').send_keys(:enter)
    expect(page).to have_css(".wtc-group h2", text: "SPグループ")
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')"))
      .to eq("次のグループ")
    find('button[aria-label="前のグループ"]').click
    expect(page).to have_css(".wtc-group h2", text: "NTグループ")
    click_link "ランディングページへ戻る"
    expect(page).to have_current_path(root_path)
  end

  it "375px幅でも横にはみ出さず、キャラを切り替えられる" do
    page.current_window.resize_to(375, 900)
    visit root_path
    find('button[aria-label="次のミツメイト"]').click
    expect(page).to have_css('[data-showcase-target="status"]', text: "ENTJ・男の子")
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"))
      .to be(true)

    click_link "すべてのミツメイトを見る →"
    find('button[aria-label="次のグループ"]').click
    expect(page).to have_css(".wtc-group h2", text: "SPグループ")
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"))
      .to be(true)
  ensure
    page.current_window.resize_to(1280, 900)
  end
end
