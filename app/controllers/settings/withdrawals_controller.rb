module Settings
  class WithdrawalsController < ApplicationController
    before_action :authenticate_user!
    before_action :reject_demo_account

    def show
      @user = current_user
      @companion = @user.companion
    end

    private

    def reject_demo_account
      return unless current_user.demo?

      redirect_to settings_path,
                  alert: "見本アカウントでは退会できません。",
                  status: :see_other
    end
  end
end
