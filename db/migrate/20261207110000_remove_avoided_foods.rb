# Food chips no longer have "I avoid": only "I like" is kept
class RemoveAvoidedFoods < ActiveRecord::Migration[8.1]
  class Preference < ActiveRecord::Base
    self.table_name = "preferences"
  end

  def up
    Preference.where("foods LIKE ?", "%avoid%").find_each do |pref|
      foods = JSON.parse(pref.foods) rescue next
      next unless foods.is_a?(Hash)

      pref.update_column(:foods, foods.select { |_, v| v == "like" }.to_json)
    end
  end

  def down; end
end
