# When the AI was last asked: a "generating" status older than Event::AI_STALE_AFTER means the job died
class AddAiStartedAtToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :suggestions_started_at, :datetime
    add_column :events, :plan_started_at, :datetime
  end
end
