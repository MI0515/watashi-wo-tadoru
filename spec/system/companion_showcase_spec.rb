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

  it "吹き出しのクリックとEnterで別の独り言になり、キャラ切り替え後もタイプが対応する" do
    { "ESTP" => "SP", "ENTJ" => "NT", "INTP" => "NT", "ESFJ" => "SJ", "INFP" => "NF" }.each do |code, group|
      type = create(:personality_type, code: code, group_code: group)
      2.times { |index| create(:monologue, personality_type: type, content: "#{code}の独り言#{index}") }
    end
    visit root_path
    quote_selector = '.wtc-character-slide:not([hidden]) [data-monologue-target="quote"]'
    first_quote = find(quote_selector).text
    find('button[aria-label="独り言を切り替える"]').click
    expect(find(quote_selector).text).not_to eq(first_quote)
    find('button[aria-label="独り言を切り替える"]').send_keys(:enter)
    expect(find(quote_selector).text).to eq(first_quote)

    [ "ENTJ", "INTP", nil, nil, "ESFJ", nil, nil, "INFP" ].each do |code|
      find('button[aria-label="次のミツメイト"]').click
      if code
        expect(page).to have_css(quote_selector, text: "#{code}の独り言")
        expect(page).to have_css(".wtc-monologue", count: 1)
      else
        expect(page).to have_no_css(".wtc-monologue")
      end
    end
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
    click_link "TOPページに戻る"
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
  it "PCは4列で足元と身長比を揃え、拡大表示をEscで閉じると元のボタンへ戻る" do
    page.current_window.resize_to(1280, 900)
    visit companions_path
    expect(page).to have_css(".wtc-gallery-enlarge", count: 9)
    dimensions = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('.wtc-group:not([hidden]) .wtc-scaled-portrait')).slice(0,4).map(e=>({height:e.getBoundingClientRect().height,bottom:Math.round(e.getBoundingClientRect().bottom)}))
    JS
    expect(dimensions.map { |item| item.fetch("bottom") }.uniq.size).to eq(1)
    expect(dimensions[2].fetch("height") / dimensions[3].fetch("height"))
      .to be_within(0.01).of(160.0 / 178)

    opener = find('button[aria-label="INTP・女の子を拡大"]')
    opener.click
    expect(page).to have_css("dialog.wtc-image-dialog[open]")
    expect(page).to have_css("#companion-preview-caption", text: "INTP・女の子")
    expect(find(".wtc-preview-image")["src"]).to include("intp-female-full")
    find("dialog.wtc-image-dialog").send_keys(:escape)
    expect(page).to have_no_css("dialog.wtc-image-dialog[open]")
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')"))
      .to eq("INTP・女の子を拡大")
  end

  it "スマホは2列で表示し、動物も拡大ボタンから開閉できる" do
    page.current_window.resize_to(375, 900)
    visit companions_path
    expect(page).to have_css(".wtc-gallery-enlarge", count: 9)
    tops = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll('.wtc-group:not([hidden]) .wtc-gallery-enlarge')).slice(0,3).map(e=>Math.round(e.getBoundingClientRect().top))
    JS
    expect(tops[0]).to eq(tops[1])
    expect(tops[2]).to be > tops[1]
    find('button[aria-label="NT・動物を拡大"]').click
    expect(page).to have_css("#companion-preview-caption", text: "NT・動物")
    click_button "閉じる"
    expect(page).to have_no_css("dialog.wtc-image-dialog[open]")
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"))
      .to be(true)
  ensure
    page.current_window.resize_to(1280, 900)
  end
end
