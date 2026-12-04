# What the organizer wants from the AI: restaurants ("eat"), activities ("activity"), or both.
# Stored as JSON in a string column, like the preferences' chips.
# Also renames the suggestions' kind "visit" to "activity".
class AddKindsToEvents < ActiveRecord::Migration[8.1]
  def up
    add_column :events, :kinds, :string, null: false, default: '["eat","activity"]'
    execute "UPDATE suggestions SET kind = 'activity' WHERE kind = 'visit'"
  end

  def down
    execute "UPDATE suggestions SET kind = 'visit' WHERE kind = 'activity'"
    remove_column :events, :kinds
  end
end
