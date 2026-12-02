class AddVotedAtToPreferences < ActiveRecord::Migration[8.1]
  def change
    # Set when the member submits their votes (they are locked afterwards)
    add_column :preferences, :voted_at, :datetime
  end
end
