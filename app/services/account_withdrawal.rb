class AccountWithdrawal
  class Error < StandardError
  end

  class DemoAccountError < Error
  end

  class AuthenticationError < Error
  end

  class AiProcessingError < Error
  end

  def initialize(user:)
    @user = user
  end

  def call(current_password:)
    @user.with_lock do
      if @user.demo?
        raise DemoAccountError, "見本アカウントでは退会できません。"
      end

      unless @user.valid_password?(current_password.to_s)
        raise AuthenticationError, "現在のパスワードが正しくありません。"
      end

      # AI生成開始とのすれ違いを防ぐため、確認から削除まで振り返りもロックする
      reflections = @user.reflections.order(:id).lock.to_a

      if reflections.any?(&:ai_response_processing?) ||
         @user.api_usage_logs.status_processing.exists?
        raise AiProcessingError,
              "AIの処理中は退会できません。処理が終了してから、もう一度お試しください。"
      end

      @user.destroy!
    end
  end
end
