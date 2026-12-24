require "rails_helper"

RSpec.describe AccountWithdrawal do
  let(:user) { create(:user) }
  let(:companion) { create(:companion) }
  let(:emotion) { create(:emotion) }

  let!(:record) do
    create(
      :reflection,
      user: user,
      companion: companion,
      status: :completed,
      completed_at: Time.current,
      favorite: true,
      emotions: [ emotion ]
    )
  end
  let!(:ongoing) do
    create(:reflection, user: user, companion: companion)
  end
  let!(:message) do
    create(:reflection_message, reflection: record)
  end
  let!(:usage_log) do
    create(:api_usage_log, reflection: record)
  end
  let!(:detached_log) do
    create(:api_usage_log, user: user, reflection: nil)
  end

  let(:service) { described_class.new(user: user) }

  it "ユーザーと保存前を含む振り返り・関連データを削除する" do
    relation_id = record.reflection_emotions.sole.id

    service.call(current_password: "test123")

    expect(User.exists?(user.id)).to be false
    expect(Reflection.exists?(record.id)).to be false
    expect(Reflection.exists?(ongoing.id)).to be false
    expect(ReflectionMessage.exists?(message.id)).to be false
    expect(ReflectionEmotion.exists?(relation_id)).to be false
    expect(ApiUsageLog.exists?(usage_log.id)).to be false
    expect(ApiUsageLog.exists?(detached_log.id)).to be false
  end

  it "他の利用者のデータと共通データは削除しない" do
    other_user = create(:user)
    other_record = create(
      :reflection,
      user: other_user,
      companion: companion,
      emotions: [ emotion ]
    )
    other_message = create(:reflection_message, reflection: other_record)
    other_log = create(:api_usage_log, reflection: other_record)
    other_relation_id = other_record.reflection_emotions.sole.id
    type_id = companion.personality_type_id

    service.call(current_password: "test123")

    expect(User.exists?(other_user.id)).to be true
    expect(Reflection.exists?(other_record.id)).to be true
    expect(ReflectionMessage.exists?(other_message.id)).to be true
    expect(ReflectionEmotion.exists?(other_relation_id)).to be true
    expect(ApiUsageLog.exists?(other_log.id)).to be true
    expect(Companion.exists?(companion.id)).to be true
    expect(PersonalityType.exists?(type_id)).to be true
    expect(Emotion.exists?(emotion.id)).to be true
  end

  [ nil, "", "wrong-password" ].each do |password|
    it "パスワードが#{password.inspect}の場合は退会を拒否する" do
      expect {
        service.call(current_password: password)
      }.to raise_error(AccountWithdrawal::AuthenticationError)

      expect(User.exists?(user.id)).to be true
      expect(Reflection.exists?(record.id)).to be true
      expect(ApiUsageLog.exists?(usage_log.id)).to be true
    end
  end

  it "見本アカウントは正しいパスワードでも削除しない" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DEMO_USER_ID")
                            .and_return(user.id.to_s)

    expect {
      service.call(current_password: "test123")
    }.to raise_error(AccountWithdrawal::DemoAccountError)

    expect(User.exists?(user.id)).to be true
    expect(Reflection.exists?(record.id)).to be true
  end

  it "振り返りがAI生成中なら退会を拒否する" do
    ongoing.update!(
      ai_response_status: :processing,
      ai_response_started_at: Time.current
    )

    expect {
      service.call(current_password: "test123")
    }.to raise_error(AccountWithdrawal::AiProcessingError)

    expect(User.exists?(user.id)).to be true
    expect(ongoing.reload).to be_ai_response_processing
  end

  it "振り返りから切り離されたAPI利用履歴も処理中なら退会を拒否する" do
    detached_log.update!(status: :processing)

    expect {
      service.call(current_password: "test123")
    }.to raise_error(AccountWithdrawal::AiProcessingError)

    expect(User.exists?(user.id)).to be true
    expect(detached_log.reload).to be_status_processing
  end

  it "削除後に例外が発生した場合はユーザーと関連データを復元する" do
    relation_id = record.reflection_emotions.sole.id

    # 実際の削除処理後に失敗を発生させ、外側のトランザクションで戻せるか確認する
    allow(user).to receive(:destroy!).and_wrap_original do |original|
      original.call
      raise ActiveRecord::RecordNotDestroyed.new("削除失敗のテスト", user)
    end

    expect {
      service.call(current_password: "test123")
    }.to raise_error(ActiveRecord::RecordNotDestroyed)

    expect(User.exists?(user.id)).to be true
    expect(Reflection.exists?(record.id)).to be true
    expect(Reflection.exists?(ongoing.id)).to be true
    expect(ReflectionMessage.exists?(message.id)).to be true
    expect(ReflectionEmotion.exists?(relation_id)).to be true
    expect(ApiUsageLog.find(usage_log.id).reflection_id).to eq(record.id)
    expect(ApiUsageLog.exists?(detached_log.id)).to be true
  end
end
