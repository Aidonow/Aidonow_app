class AddSuggestionsStatusToEvents < ActiveRecord::Migration[8.1]
  def change
    # nil (never generated) | "generating" | "ready" | "failed"
    add_column :events, :suggestions_status, :string
  end
end
