class RecordsController < ApplicationController
  before_action :authenticate_user!
  before_action :redirect_to_pending_onboarding

  def index
    @favorites_only = false
    load_records
  end

  def favorites
    @favorites_only = true
    load_records

    render :index
  end

  def show
    # 本人の保存済み記録に限定し、他人の記録や対話中の振り返りは表示しない
    @record = current_user.reflections.completed
                          .includes(:emotions, companion: :personality_type)
                          .find(params[:id])
    @companion = @record.companion
    @messages = @record.reflection_messages.order(:position)
  end

  def destroy
    # 本人の保存済み記録に限定し、他人の記録や対話中の振り返りは削除しない
    record = current_user.reflections.completed.find(params[:id])
    record.destroy!

    redirect_to records_path,
                notice: "記録を削除しました。",
                status: :see_other
  end

  private

  def load_records
    @companion = current_user.companion
    @records = current_user.reflections.completed
    @records = @records.where(favorite: true) if @favorites_only

    @records = @records.includes(companion: :personality_type)
                       .order(completed_at: :desc, id: :desc)
  end

  def redirect_to_pending_onboarding
    next_path = pending_onboarding_path_for(current_user)
    redirect_to next_path if next_path
  end
end
