class CompanionShowcase
  Entry = Data.define(:key, :label, :group_code, :appearance) do
    def image_path
      "showcase/#{key}.png"
    end

    def personality_code
      appearance == "animal" ? ANIMAL_TYPES.fetch(group_code) : key.split("-").first.upcase
    end

    def height_cm
      return if appearance == "animal"

      HEIGHTS_CM.fetch(key.split("-").first.upcase).fetch(appearance)
    end

    def gallery_style
      bounds = IMAGE_BOUNDS.fetch(key)
      width = bounds.fetch("right") - bounds.fetch("left")
      height = bounds.fetch("bottom") - bounds.fetch("top")
      ratio = height_cm ? height_cm.fdiv(MAX_HEIGHT_CM) : 0.7

      {
        "--height-ratio" => ratio,
        "--image-aspect" => width.fdiv(height),
        "--source-width" => "#{bounds.fetch('width').fdiv(width) * 100}%",
        "--source-left" => "#{-bounds.fetch('left').fdiv(width) * 100}%",
        "--source-top" => "#{-bounds.fetch('top').fdiv(height) * 100}%"
      }.map { |property, value| "#{property}: #{value}" }.join("; ")
    end
  end

  GROUP_TYPES = {
    "NT" => %w[INTJ INTP ENTJ ENTP],
    "SP" => %w[ISTP ISFP ESTP ESFP],
    "NF" => %w[INFJ INFP ENFJ ENFP],
    "SJ" => %w[ISTJ ISFJ ESTJ ESFJ]
  }.freeze

  ANIMAL_TYPES = { "NT" => "INTP", "SP" => "ISTP", "NF" => "INFP", "SJ" => "ESFJ" }.freeze

  HEIGHTS_CM = {
    "INTP" => { "male" => 178, "female" => 160 },
    "ENTP" => { "male" => 170, "female" => 145 },
    "INTJ" => { "male" => 178, "female" => 155 },
    "ENTJ" => { "male" => 188, "female" => 150 },
    "INFJ" => { "male" => 175, "female" => 162 },
    "ENFJ" => { "male" => 175, "female" => 158 },
    "INFP" => { "male" => 168, "female" => 152 },
    "ENFP" => { "male" => 182, "female" => 160 },
    "ISTP" => { "male" => 175, "female" => 160 },
    "ISFP" => { "male" => 173, "female" => 155 },
    "ESFP" => { "male" => 178, "female" => 160 },
    "ESTP" => { "male" => 182, "female" => 158 },
    "ISTJ" => { "male" => 135, "female" => 165 },
    "ESTJ" => { "male" => 182, "female" => 168 },
    "ISFJ" => { "male" => 175, "female" => 156 },
    "ESFJ" => { "male" => 180, "female" => 157 }
  }.freeze
  MAX_HEIGHT_CM = HEIGHTS_CM.values.flat_map(&:values).max

  # 画像を差し替える際は、透明な余白を除いた描画範囲も再計測する
  IMAGE_BOUNDS = JSON.parse(Rails.root.join("config/companion_image_bounds.json").read).freeze

  # 紹介する画像と、初期設定で実際に選択できるミツメイトを分けて管理する
  ENTRIES = GROUP_TYPES.flat_map do |group, types|
    people = types.flat_map do |type|
      { "female" => "女の子", "male" => "男の子" }.map do |appearance, label|
        Entry.new(key: "#{type.downcase}-#{appearance}-full", label: "#{type}・#{label}",
                  group_code: group, appearance: appearance)
      end
    end
    people + [ Entry.new(key: "#{group.downcase}-animal", label: "#{group}・動物",
                         group_code: group, appearance: "animal") ]
  end.freeze

  FEATURED_KEYS = %w[
    estp-female-full entj-male-full nt-animal istp-female-full istj-male-full
    sj-animal entp-female-full esfp-male-full nf-animal
  ].freeze

  def self.featured
    FEATURED_KEYS.map do |key|
      entry = ENTRIES.find { |candidate| candidate.key == key }
      key == "nt-animal" ? entry.with(label: "INTP・動物") : entry
    end
  end

  def self.groups
    ENTRIES.group_by(&:group_code)
  end
end
