require "rails_helper"

RSpec.describe Reflection, type: :model do
  it "感情未選択でも保存でき、初期状態は対話中になる" do
    reflection = create(:reflection)

    reflection.reload
    expect(reflection).to be_in_progress
    expect(reflection).to be_ai_response_idle
    expect(reflection.ai_response_started_at).to be_nil
    expect(reflection.emotions).to be_empty
    expect(reflection.completed_at).to be_nil
  end

  it "最初の入力が空白だけなら無効になる" do
    reflection = build(:reflection, initial_text: "   ")

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:initial_text, :blank)).to be true
  end

  it "最初の入力が400文字なら有効になる" do
    reflection = build(:reflection, initial_text: "あ" * 400)

    expect(reflection).to be_valid
  end

  it "最初の入力が401文字なら無効になる" do
    reflection = build(:reflection, initial_text: "あ" * 401)

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:initial_text, :too_long)).to be true
  end

  it "ユーザーがなければ無効になる" do
    reflection = build(:reflection, user: nil)

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:user, :blank)).to be true
  end

  it "ミツメイトがなければ無効になる" do
    reflection = build(:reflection, companion: nil)

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:companion, :blank)).to be true
  end

  it "定義されていない状態は無効になる" do
    reflection = build(:reflection, status: "unknown")

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:status, :inclusion)).to be true
  end

  it "状態が未設定なら無効になる" do
    reflection = build(:reflection, status: nil)

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:status, :inclusion)).to be true
  end

  it "AI返信が失敗しても、振り返り自体は対話中のままになる" do
    reflection = create(:reflection, ai_response_status: :failed)

    reflection.reload
    expect(reflection).to be_ai_response_failed
    expect(reflection).to be_in_progress
    expect(reflection.completed_at).to be_nil
  end

  it "定義されていないAI返信の状態は無効になる" do
    reflection = build(:reflection, ai_response_status: "unknown")

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:ai_response_status, :inclusion)).to be true
  end

  it "保存前から、それぞれ異なる送信IDを持つ" do
    first = described_class.new
    second = described_class.new

    expect(first.submission_token).to be_present
    expect(second.submission_token).to be_present
    expect(first.submission_token).not_to eq(second.submission_token)
  end

  it "送信IDが空欄なら無効になる" do
    reflection = build(:reflection, submission_token: nil)

    expect(reflection).to be_invalid
    expect(reflection.errors.of_kind?(:submission_token, :blank)).to be true
  end

  it "同じ利用者の同じ送信IDをDB側でも重複保存できない" do
    original = create(:reflection)
    duplicate = build(
      :reflection,
      user: original.user,
      companion: original.companion,
      submission_token: original.submission_token
    )

    expect {
      # 制約違反で、他のテスト処理までトランザクションが失敗状態にならないようにする
      described_class.transaction(requires_new: true) do
        duplicate.save!
      end
    }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe "お気に入り状態" do
    it "初期状態はお気に入り未登録になる" do
      reflection = create(:reflection)

      expect(reflection.reload.favorite).to be false
    end

    it "お気に入りの登録・解除を保存できる" do
      reflection = create(:reflection)

      reflection.update!(favorite: true)
      expect(reflection.reload.favorite).to be true

      reflection.update!(favorite: false)
      expect(reflection.reload.favorite).to be false
    end

    it "未設定なら無効になる" do
      reflection = build(:reflection, favorite: nil)

      expect(reflection).to be_invalid
      expect(reflection.errors.of_kind?(:favorite, :inclusion)).to be true
    end

    it "モデルの検証を省略してもDBへ未設定を保存できない" do
      reflection = create(:reflection)

      expect {
        described_class.transaction(requires_new: true) do
          reflection.update_column(:favorite, nil)
        end
      }.to raise_error(ActiveRecord::NotNullViolation)
    end
  end
end
