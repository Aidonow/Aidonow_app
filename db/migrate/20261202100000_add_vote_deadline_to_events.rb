class AddVoteDeadlineToEvents < ActiveRecord::Migration[8.1]
  def change
    # Set when the organizer launches the vote; nil = vote not launched yet
    add_column :events, :vote_deadline, :datetime
  end
end
