class AddUsernameToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :username, :string
    # Existing users keep the name they were shown until now: "lea@test.io" → "Lea"
    execute <<~SQL
      UPDATE users
      SET username = UPPER(LEFT(split_part(email, '@', 1), 1)) || LOWER(SUBSTRING(split_part(email, '@', 1) FROM 2))
      WHERE username IS NULL
    SQL
  end

  def down
    remove_column :users, :username
  end
end
