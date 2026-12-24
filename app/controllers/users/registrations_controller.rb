module Users
  class RegistrationsController < Devise::RegistrationsController
    def edit
      redirect_to settings_path, status: :see_other
    end

    def update
      redirect_to settings_path,
                  alert: "アカウント情報は設定画面から変更してください。",
                  status: :see_other
    end

    def destroy
      AccountWithdrawal.new(user: current_user).call(
        current_password: params.dig(:user, :current_password)
      )

      Devise.sign_out_all_scopes ? sign_out : sign_out(resource_name)
      reset_session

      redirect_to root_path,
                  notice: "退会が完了しました。ご利用ありがとうございました。",
                  status: :see_other
    rescue AccountWithdrawal::Error => error
      render_withdrawal_error(error.message)
    rescue ActiveRecord::RecordNotDestroyed, ActiveRecord::InvalidForeignKey
      render_withdrawal_error(
        "退会処理を完了できませんでした。時間をおいて、もう一度お試しください。"
      )
    end

    private

    def render_withdrawal_error(message)
      # ロールバック後のDBの状態を使い、削除途中のモデル状態を画面へ持ち込まない
      @user = current_user.reload
      @companion = @user.companion
      @user.errors.add(:base, message)

      render "settings/withdrawals/show",
             status: :unprocessable_content
    end
  end
end
