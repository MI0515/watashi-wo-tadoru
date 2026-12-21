class PagesController < ApplicationController
  before_action :set_return_path, only: [ :terms, :privacy ]

  def home
    @featured_companions = CompanionShowcase.featured
    @showcase_monologues = PersonalityType.where(code: @featured_companions.map(&:personality_code))
                                         .includes(:monologues).index_by(&:code)
                                         .transform_values { |type| type.monologues.map(&:content) }
  end

  def companions
    @companion_groups = CompanionShowcase.groups
  end

  def terms
  end

  def privacy
  end

  private

  def set_return_path
    # 外部サイトを戻り先にせず、参照元がない場合はTOPへ戻す
    @return_path = url_from(request.referer) || root_path
  end
end
