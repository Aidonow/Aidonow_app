class AddGooglePlaceToSuggestions < ActiveRecord::Migration[8.1]
  def change
    add_column :suggestions, :google_place_id, :string
    add_column :suggestions, :photo_url, :string
    add_column :suggestions, :photo_attribution, :string
  end
end
