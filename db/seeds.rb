# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end

# 4グループごとに、16タイプの初期データを用意する
# %w[...]は、文字列の配列を短く書くRubyの記法
personality_type_groups = {
  "NT" => %w[INTJ INTP ENTJ ENTP],
  "NF" => %w[INFJ INFP ENFJ ENFP],
  "SP" => %w[ISTP ISFP ESTP ESFP],
  "SJ" => %w[ISTJ ISFJ ESTJ ESFJ]
}

personality_type_groups.each do |group_code, codes|
  codes.each do |code|
    # 同じコードがあれば再利用し、なければ新しく作る
    personality_type = PersonalityType.find_or_initialize_by(code: code)

    # 既存データも、定義したグループにそろえる
    personality_type.update!(group_code: group_code)
  end
end

# 敬語で話すミツメイトのタイプ
polite_type_codes = %w[ISTJ ISFJ INFJ INTJ]

# 各タイプに動物のミツメイトを1件ずつ登録する
personality_type_groups.each do |group_code, codes|
  codes.each do |code|
    personality_type = PersonalityType.find_by!(code: code)

    # 動物画像はグループ単位で共有する
    image_prefix = group_code.downcase

    speaking_style = polite_type_codes.include?(code) ? "polite" : "casual"

    companion = Companion.find_or_initialize_by(
      personality_type: personality_type,
      appearance_type: "animal"
    )

    companion.update!(
      sd_image_path: "companions/#{image_prefix}-animal-sd.png",
      full_image_path: "companions/#{image_prefix}-animal-full.png",
      speaking_style: speaking_style
    )
  end
end

# 男の子・女の子は、画像がそろっているタイプだけ登録する
companion_image_dir = Rails.root.join("app/assets/images/companions")

PersonalityType.find_each do |personality_type|
  image_prefix = personality_type.code.downcase
  speaking_style = polite_type_codes.include?(personality_type.code) ? "polite" : "casual"

  %w[male female].each do |appearance_type|
    sd_path = "companions/#{image_prefix}-#{appearance_type}-sd.png"
    full_path = "companions/#{image_prefix}-#{appearance_type}-full.png"
    icon_path = "companions/#{image_prefix}-#{appearance_type}-icon.png"

    # 表示場所によって使う画像が異なるため、3種類そろった場合だけ登録する
    next unless [ sd_path, full_path, icon_path ].all? { |path|
      Rails.root.join("app/assets/images", path).file?
}

    companion = Companion.find_or_initialize_by(
      personality_type: personality_type,
      appearance_type: appearance_type
    )

    companion.update!(
      sd_image_path: sd_path,
      full_image_path: full_path,
      speaking_style: speaking_style
    )
  end
end

# タイプごとの独り言をYAMLファイルから読み込む
require "yaml"

monologue_data = YAML.safe_load_file(
  Rails.root.join("db/seeds/monologues.yml")
)

# 途中で失敗した場合は、独り言の登録をまとめて取り消す
Monologue.transaction do
  monologue_data.each do |code, contents|
    personality_type = PersonalityType.find_by!(code: code)

    contents.each do |content|
      # 同じタイプ・本文が登録済みなら再利用する
      personality_type.monologues.find_or_create_by!(content: content)
    end
  end
end

# モックと同じ順番で、感情の選択肢を用意する
emotion_names = %w[
  うれしい 楽しい 安心 満足 モヤモヤ イライラ 不安 心配 こわい 不愉快
  悲しい 寂しい 疲れた 憂鬱 退屈 焦っている 悔しい 何も感じない よく分からない
]

Emotion.transaction do
  emotion_names.each.with_index(1) do |name, display_order|
    emotion = Emotion.find_or_initialize_by(name: name)
    emotion.update!(display_order: display_order)
  end
end
