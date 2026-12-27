class CompanionSelectionPortrait
  # ほぼ透明な画素を余白に含めないため、アルファ値16以上の範囲を使用する
  # 画像の差し替え時は、同じ基準でcompanions用の描画範囲も再計測する
  IMAGE_BOUNDS = JSON.parse(Rails.root.join("config/companion_selection_image_bounds.json").read).freeze
  ANIMAL_HEIGHT_RATIO = 0.78

  def initialize(companion)
    @companion = companion
  end

  def height_ratio
    return ANIMAL_HEIGHT_RATIO if @companion.appearance_type == "animal"

    height = CompanionShowcase::HEIGHTS_CM.fetch(@companion.personality_type.code)
                                        .fetch(@companion.appearance_type)
    height.fdiv(CompanionShowcase::MAX_HEIGHT_CM)
  end

  def style
    bounds = IMAGE_BOUNDS.fetch(@companion.full_image_path)
    width = bounds.fetch("right") - bounds.fetch("left")
    height = bounds.fetch("bottom") - bounds.fetch("top")

    {
      "--portrait-height-ratio" => height_ratio,
      "--portrait-aspect" => width.fdiv(height),
      "--portrait-source-width" => "#{bounds.fetch('width').fdiv(width) * 100}%",
      "--portrait-source-left" => "#{-bounds.fetch('left').fdiv(width) * 100}%",
      "--portrait-source-top" => "#{-bounds.fetch('top').fdiv(height) * 100}%"
    }.map { |property, value| "#{property}: #{value}" }.join("; ")
  end
end
