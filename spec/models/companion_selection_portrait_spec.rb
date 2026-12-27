require "rails_helper"

RSpec.describe CompanionSelectionPortrait, type: :model do
  def portrait(code, appearance)
    type = build(:personality_type, code: code)
    described_class.new(build(:companion, personality_type: type, appearance_type: appearance))
  end

  it "身長135cmのISTJ男性を、165cmの女性より小さくする" do
    expect(portrait("ISTJ", "male").height_ratio).to eq(135.fdiv(188))
    expect(portrait("ISTJ", "female").height_ratio).to eq(165.fdiv(188))
  end

  it "動物には人物の身長を適用しない" do
    expect(portrait("ISTJ", "animal").height_ratio).to eq(described_class::ANIMAL_HEIGHT_RATIO)
  end

  it "full画像の寸法と、保存した描画範囲が整合している" do
    paths = Dir.glob(Rails.root.join("app/assets/images/companions/*-full.png"))
    expect(described_class::IMAGE_BOUNDS.keys.sort).to eq(paths.map { |path| "companions/#{File.basename(path)}" }.sort)

    described_class::IMAGE_BOUNDS.each do |path, bounds|
      dimensions = Rails.root.join("app/assets/images", path).binread[16, 8].unpack("NN")
      expect([ bounds.fetch("width"), bounds.fetch("height") ]).to eq(dimensions)
      expect(bounds.fetch("right")).to be_between(bounds.fetch("left") + 1, dimensions.first)
      expect(bounds.fetch("bottom")).to be_between(bounds.fetch("top") + 1, dimensions.last)
    end
  end
end
