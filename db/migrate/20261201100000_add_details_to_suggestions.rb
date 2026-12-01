class AddDetailsToSuggestions < ActiveRecord::Migration[8.1]
  def change
    # Fields shown on the vote cards (prototypes/assets/07-vote-eat.svg).
    # `content` stays: it holds the AI's reasons, one per line.
    add_column :suggestions, :name, :string
    add_column :suggestions, :kind, :string, null: false, default: "eat" # "eat" or "visit"
    add_column :suggestions, :emoji, :string
    add_column :suggestions, :label, :string # "Lebanese", "Museum"...
    add_column :suggestions, :price, :string # "£", "Free"...
    add_column :suggestions, :area, :string  # "Bankside"
    add_index  :suggestions, [:event_id, :kind]

    # One vote per person per suggestion: tapping again changes the vote
    add_index :votes, [:suggestion_id, :user_id], unique: true
  end
end
