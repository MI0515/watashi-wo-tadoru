require "rails_helper"

RSpec.describe ReflectionResume, type: :model do
  let(:reflection) { create(:reflection) }

  [
    [ "対話途中", :idle, 1, false, false, "振り返りを再開する" ],
    [ "初回返信の生成中", :processing, 0, false, false, "返答の状態を確認する" ],
    [ "初回返信の生成失敗", :failed, 0, false, false, "振り返りを再開する" ],
    [ "最後の返信の生成中", :processing, 6, false, false, "返答の状態を確認する" ],
    [ "最後の返信の生成失敗", :failed, 6, false, false, "振り返りを再開する" ],
    [ "対話終了", :idle, 7, false, true, "まとめを確認する" ],
    [ "まとめ生成中", :processing, 7, false, true, "まとめの状態を確認する" ],
    [ "まとめ生成失敗", :failed, 7, false, true, "まとめを確認する" ],
    [ "まとめ生成済み", :idle, 0, true, true, "まとめを確認する" ]
  ].each do |state, status, message_count, summary, summary_destination, label|
    it "#{state}の遷移先種別とボタン文言を返す" do
      reflection.update!(ai_response_status: status)
      message_count.times do |index|
        create(:reflection_message, reflection: reflection,
               role: index.even? ? :assistant : :user, position: index + 1)
      end
      reflection.update!(title: "振り返りのまとめ", insight: "話を聞いてほしかった。") if summary

      resume = described_class.new(reflection)

      expect(resume.reflection).to eq(reflection)
      expect(!!resume.summary?).to eq(summary_destination)
      expect(resume.button_label).to eq(label)
    end
  end
end
