# The trip plan built by the AI after the vote (TripPlanGenerator), and its progress on the event
class AddAiPlanToResults < ActiveRecord::Migration[8.1]
  def change
    add_column :results, :plan, :jsonb
    add_column :events, :plan_status, :string
  end
end
