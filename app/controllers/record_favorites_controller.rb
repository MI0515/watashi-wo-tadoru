class RecordFavoritesController < ApplicationController
  before_action :authenticate_user!
  before_action :redirect_to_pending_onboarding
  before_action :load_record

  def create
    update_favorite(true, "お気に入りに登録しました。")
  end

  def destroy
    update_favorite(false, "お気に入りを解除しました。")
  end

  private

  def redirect_to_pending_onboarding
    next_path = pending_onboarding_path_for(current_user)
    redirect_to next_path if next_path
  end

  def load_record
    # 他人の記録や対話中の振り返りを更新しないよう、本人の保存済み記録に限定する
    @record = current_user.reflections.completed.find(params[:record_id])
  end

  def update_favorite(value, success_message)
    @favorites_only = params[:favorites_only] == "1"
    succeeded = @record.update(favorite: value)

    if succeeded
      @success_message = success_message
    else
      # 保存に失敗した代入値を、登録済みの状態として表示しない
      @record.reload
      @error_message = "お気に入りの更新に失敗しました。もう一度お試しください。"
    end

    @remove_card = succeeded && @favorites_only && !@record.favorite?
    @favorites_empty = @remove_card &&
      !current_user.reflections.completed.where(favorite: true).exists?

    respond_to do |format|
      format.turbo_stream do
        render :update,
               status: succeeded ? :ok : :unprocessable_content
      end

      format.html do
        destination = @favorites_only ? favorites_records_path : record_path(@record)

        if succeeded
          redirect_to destination,
                      notice: @success_message,
                      status: :see_other
        else
          redirect_to destination,
                      alert: @error_message,
                      status: :see_other
        end
      end
    end
  end
end
