class AddConstraintsAndMessageToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :constraints, :string
    add_column :preferences, :message, :string
  end
end
