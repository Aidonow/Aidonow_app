class AddPhotoUrlToSuggestions < ActiveRecord::Migration[8.1]
  def change
    add_column :suggestions, :photo_url, :string
  end
end
