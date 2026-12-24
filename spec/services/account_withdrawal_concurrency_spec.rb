require "rails_helper"

RSpec.describe AccountWithdrawal, "AI処理との同時実行" do
  # 別のDB接続にも準備データを見せ、実際の行ロックで競合させるために必要
  self.use_transactional_tests = false

  before do
    @threads = []
    @gates = []
    companion = create(:companion)
    @companion_id = companion.id
    @type_id = companion.personality_type_id
    user = create(:user)
    @user_id = user.id
    @reflection_id = create(:reflection, user: user, companion: companion).id
    @response = instance_double(
      OpenAI::Models::Responses::Response,
      id: "response-withdrawal-concurrency", usage: nil, output_text: "そのとき、どんな気持ちだった？"
    )
    @client = instance_double(OpenaiClient)
    expect(OpenaiClient).not_to receive(:new)
  end

  after do
    # 途中の期待値で失敗しても待機を解除し、ロックを解放してから自分のデータだけ片付ける
    @gates.each { |gate| gate << :release }
    @threads.each do |thread|
      next if thread.join(5)

      thread.kill
      thread.join
    end
    User.where(id: @user_id).find_each(&:destroy!)
    Companion.where(id: @companion_id).delete_all
    PersonalityType.where(id: @type_id).delete_all
  end

  it "AIの応答待ち中は退会を拒否し、AIの保存完了後に退会できる" do
    api_started = Queue.new
    response_gate = gate
    allow(@client).to receive(:call).once do
      api_started << :waiting
      await_event(response_gate)
      @response
    end

    ai_result = start_worker do
      reflection = Reflection.find(@reflection_id)
      dialogue = ReflectionDialogue.new(reflection: reflection, client: @client)
      ReflectionInitialReply.new(reflection: reflection, dialogue: dialogue).call
    end
    expect(await_event(api_started)).to eq(:waiting)
    expect(Reflection.find(@reflection_id)).to be_ai_response_processing
    expect(ApiUsageLog.where(user_id: @user_id).sole).to be_status_processing

    withdrawal_result = start_worker do
      described_class.new(user: User.find(@user_id)).call(current_password: "test123")
    end
    status, error = await_event(withdrawal_result)
    expect(status).to eq(:error)
    expect(error).to be_a(described_class::AiProcessingError)
    expect(User.exists?(@user_id)).to be true

    response_gate << :release
    expect(await_event(ai_result).first).to eq(:ok)
    expect(Reflection.find(@reflection_id)).to be_ai_response_idle
    expect(ReflectionMessage.where(reflection_id: @reflection_id).sole.content)
      .to eq(@response.output_text)
    expect(ApiUsageLog.where(user_id: @user_id).sole).to be_status_succeeded

    described_class.new(user: User.find(@user_id)).call(current_password: "test123")
    expect(User.exists?(@user_id)).to be false
    expect(Reflection.exists?(@reflection_id)).to be false
    expect(ApiUsageLog.where(user_id: @user_id)).to be_empty
  end

  it "退会が先にロックした場合、待機していたAI生成は削除後にAPIを呼び出さない" do
    withdrawal_locked = Queue.new
    delete_gate = gate
    withdrawal_user = User.find(@user_id)
    allow(withdrawal_user).to receive(:destroy!).and_wrap_original do |original|
      withdrawal_locked << :locked
      await_event(delete_gate)
      original.call
    end
    expect(@client).not_to receive(:call)

    withdrawal_result = start_worker do
      described_class.new(user: withdrawal_user).call(current_password: "test123")
    end
    expect(await_event(withdrawal_locked)).to eq(:locked)

    ai_pid = Queue.new
    ai_result = start_worker do
      reflection = Reflection.find(@reflection_id)
      dialogue = ReflectionDialogue.new(reflection: reflection, client: @client)
      ai_pid << ApplicationRecord.connection.select_value("SELECT pg_backend_pid()")
      ReflectionInitialReply.new(reflection: reflection, dialogue: dialogue).call
    end
    wait_until_blocked(await_event(ai_pid))

    delete_gate << :release
    expect(await_event(withdrawal_result).first).to eq(:ok)
    status, error = await_event(ai_result)
    expect(status).to eq(:error)
    expect(error).to be_a(ActiveRecord::RecordNotFound)
    expect(User.exists?(@user_id)).to be false
    expect(Reflection.exists?(@reflection_id)).to be false
    expect(ReflectionMessage.where(reflection_id: @reflection_id)).to be_empty
    expect(ApiUsageLog.where(user_id: @user_id)).to be_empty
  end

  it "生成開始の更新と退会が重なってもデッドロックせず退会を拒否する" do
    generation_locked = Queue.new
    generation_gate = gate
    api_started = Queue.new
    response_gate = gate
    reflection = Reflection.find(@reflection_id)
    allow(reflection).to receive(:update!).and_wrap_original do |original, attributes|
      result = original.call(attributes)
      if attributes[:ai_response_status] == :processing
        generation_locked << :locked
        await_event(generation_gate)
      end
      result
    end
    allow(@client).to receive(:call).once do
      api_started << :waiting
      await_event(response_gate)
      @response
    end

    ai_result = start_worker do
      dialogue = ReflectionDialogue.new(reflection: reflection, client: @client)
      ReflectionInitialReply.new(reflection: reflection, dialogue: dialogue).call
    end
    expect(await_event(generation_locked)).to eq(:locked)

    withdrawal_pid = Queue.new
    withdrawal_result = start_worker do
      user = User.find(@user_id)
      withdrawal_pid << ApplicationRecord.connection.select_value("SELECT pg_backend_pid()")
      described_class.new(user: user).call(current_password: "test123")
    end
    wait_until_blocked(await_event(withdrawal_pid))

    generation_gate << :release
    status, error = await_event(withdrawal_result)
    expect(status).to eq(:error)
    expect(error).to be_a(described_class::AiProcessingError)
    expect(await_event(api_started)).to eq(:waiting)
    expect(User.exists?(@user_id)).to be true

    response_gate << :release
    expect(await_event(ai_result).first).to eq(:ok)
    expect(Reflection.find(@reflection_id)).to be_ai_response_idle
    expect(ReflectionMessage.where(reflection_id: @reflection_id).count).to eq(1)
    expect(ApiUsageLog.where(user_id: @user_id).sole).to be_status_succeeded
  end

  it "まとめ生成の応答待ち中も退会を拒否し、まとめを保存できる" do
    reflection = Reflection.find(@reflection_id)
    create(:reflection_message, reflection: reflection, role: :assistant, position: 1)
    3.times do |index|
      create(:reflection_message, reflection: reflection, role: :user, position: index * 2 + 2)
      create(:reflection_message, reflection: reflection, role: :assistant, position: index * 2 + 3)
    end
    summary = { "title" => "話したかった気持ち", "insight" => "相談したかったことが見えてきた。" }
    response = instance_double(
      OpenAI::Models::Responses::Response,
      id: "response-summary-withdrawal-concurrency", usage: nil, output_text: summary.to_json
    )
    api_started = Queue.new
    response_gate = gate
    allow(@client).to receive(:call).once do
      api_started << :waiting
      await_event(response_gate)
      response
    end

    ai_result = start_worker do
      current_reflection = Reflection.find(@reflection_id)
      generator = ReflectionSummaryGenerator.new(reflection: current_reflection, client: @client)
      ReflectionSummary.new(reflection: current_reflection, generator: generator).call
    end
    expect(await_event(api_started)).to eq(:waiting)
    log = ApiUsageLog.where(user_id: @user_id).sole
    expect(log).to be_request_kind_summary
    expect(log).to be_status_processing

    withdrawal_result = start_worker do
      described_class.new(user: User.find(@user_id)).call(current_password: "test123")
    end
    status, error = await_event(withdrawal_result)
    expect(status).to eq(:error)
    expect(error).to be_a(described_class::AiProcessingError)

    response_gate << :release
    expect(await_event(ai_result).first).to eq(:ok)
    saved = Reflection.find(@reflection_id)
    expect(saved).to be_ai_response_idle
    expect(saved.attributes.slice(*summary.keys)).to eq(summary)
    expect(log.reload).to be_status_succeeded
    expect(User.exists?(@user_id)).to be true
  end

  def gate
    Queue.new.tap { |queue| @gates << queue }
  end

  def await_event(queue)
    queue.pop(timeout: 10) || raise("同時実行テストの同期が10秒以内に完了しなかった")
  end

  def start_worker(&operation)
    results = Queue.new
    @threads << Thread.new do
      result = begin
        ApplicationRecord.connection_pool.with_connection do |connection|
          connection.execute("SET lock_timeout = '5s'")
          begin
            [ :ok, operation.call ]
          ensure
            connection.execute("RESET lock_timeout")
          end
        end
      rescue StandardError => error
        [ :error, error ]
      end
      results << result
    end
    results
  end

  def wait_until_blocked(pid)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    loop do
      blocked = ApplicationRecord.connection.select_value(
        "SELECT cardinality(pg_blocking_pids(#{Integer(pid)})) > 0"
      )
      return if blocked

      if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        raise "想定したDBロック待ちが発生しなかった"
      end
      Thread.pass
    end
  end
end
