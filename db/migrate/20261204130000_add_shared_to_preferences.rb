# "Cancel" on your shared profile now hides it instead of deleting it,
# so sharing again brings back the choices you made for this event.
class AddSharedToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :shared, :boolean, null: false, default: true
  end
end
