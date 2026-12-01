# A preference without event is the user's profile (defaults for every trip)
class AllowProfilePreferenceWithoutEvent < ActiveRecord::Migration[8.1]
  def change
    change_column_null :preferences, :event_id, true
  end
end
