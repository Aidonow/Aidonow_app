# What each member wants for this event: kinds of places to eat and drink, kinds of activities.
# Stored as JSON in string columns, like interests. Only set on an event's preference, never on the profile.
class AddStylesToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :eat_styles, :string
    add_column :preferences, :activity_styles, :string
  end
end
