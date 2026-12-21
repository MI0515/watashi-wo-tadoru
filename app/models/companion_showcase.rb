class CompanionShowcase
  Entry = Data.define(:key, :label, :group_code, :appearance) do
    def image_path
      "showcase/#{key}.png"
    end
  end

  GROUP_TYPES = {
    "NT" => %w[INTJ INTP ENTJ ENTP],
    "SP" => %w[ISTP ISFP ESTP ESFP],
    "NF" => %w[INFJ INFP ENFJ ENFP],
    "SJ" => %w[ISTJ ISFJ ESTJ ESFJ]
  }.freeze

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
