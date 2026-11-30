class CreatePreferences < ActiveRecord::Migration[8.1]
  def change
    create_table :preferences do |t|
      t.references :user, null: false, foreign_key: true
      t.references :event, null: false, foreign_key: true
      t.string :foods
      t.string :interests
      t.string :budgets
      t.string :notes

      t.timestamps
    end
  end
end
