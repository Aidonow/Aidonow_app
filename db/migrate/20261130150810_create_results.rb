class CreateResults < ActiveRecord::Migration[8.1]
  def change
    create_table :results do |t|
      t.references :event, null: false, foreign_key: true
      t.string :content

      t.timestamps
    end
  end
end
