class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :events do |t|
      t.string :destination
      t.time :time_from
      t.time :time_to
      t.references :user, null: false, foreign_key: true
      t.string :title
      t.string :category
      t.string :invitation_link

      t.timestamps
    end
  end
end
