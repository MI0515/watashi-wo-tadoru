class ReflectionResume
  attr_reader :reflection

  def initialize(reflection)
    @reflection = reflection

    # まとめの状態判定には、追加返信だけでなく最後のAI返信の保存も必要
    @summary = reflection.summary_available? ||
               (reflection.additional_reply_limit_reached? &&
                reflection.reflection_messages.order(:position).last&.assistant?)
  end

  def summary?
    @summary
  end

  def button_label
    return "まとめを確認する" if reflection.summary_available?

    if reflection.ai_response_processing?
      summary? ? "まとめの状態を確認する" : "返答の状態を確認する"
    else
      summary? ? "まとめを確認する" : "振り返りを再開する"
    end
  end
end
