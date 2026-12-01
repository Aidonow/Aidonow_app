class ChangeTimeColumnsToDatetimeOnEvents < ActiveRecord::Migration[8.1]
  def change
    remove_column :events, :time_from, :time
    remove_column :events, :time_to, :time
    add_column :events, :time_from, :datetime
    add_column :events, :time_to, :datetime
  end
end
