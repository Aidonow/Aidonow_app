class CreateSuggestions < ActiveRecord::Migration[8.1]
  def change
    create_table :suggestions do |t|
      t.references :event, null: false, foreign_key: true
      t.string :content

      t.timestamps
    end
  end
end
