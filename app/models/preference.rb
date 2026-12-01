class Preference < ApplicationRecord
  CONSTRAINTS = { "vegetarian" => "🌱 Vegetarian", "dog" => "🐶 Bringing my dog",
                  "wheelchair" => "♿ Wheelchair access" }.freeze
  BUDGETS = %w[£ ££ £££].freeze
  FOODS = { "japanese" => "🍣 Japanese", "italian" => "🍝 Italian", "british" => "🥧 British",
            "lebanese" => "🧆 Lebanese", "korean" => "🥢 Korean", "french" => "🥐 French",
            "indian" => "🍛 Indian", "mexican" => "🌮 Mexican", "chinese" => "🥟 Chinese" }.freeze
  FOOD_CHOICES = %w[like avoid].freeze
  INTERESTS = { "culture" => "🏛️ Culture", "nature" => "🌳 Nature", "foodie" => "🧀 Foodie",
                "terrace" => "☀️ Terrace", "nightlife" => "🌙 Nightlife", "shopping" => "🛍️ Shopping" }.freeze

  belongs_to :user
  belongs_to :event

  # Stored as JSON in string columns
  serialize :constraints, coder: JSON, type: Array
  serialize :interests,   coder: JSON, type: Array
  serialize :foods,       coder: JSON, type: Hash # { "japanese" => "like", "korean" => "avoid" }

  before_validation :clean_choices

  validates :user_id, uniqueness: { scope: :event_id }
  validates :budgets, inclusion: { in: BUDGETS }, allow_blank: true

  # Readable details for the AI prompt (labels without emoji)
  def prompt_details
    label = ->(options, keys) { keys.map { |k| options[k].to_s.split(" ", 2).last }.join(", ") }
    { "Likes" => label.(FOODS, liked_foods), "Avoids" => label.(FOODS, avoided_foods),
      "Interests" => label.(INTERESTS, interests), "Constraints" => label.(CONSTRAINTS, constraints),
      "Budget" => budgets, "Personal note" => notes }.compact_blank
  end

  def liked_foods   = foods.select { |_, v| v == "like" }.keys
  def avoided_foods = foods.select { |_, v| v == "avoid" }.keys

  private

  # Drop blanks from checkbox arrays and anything not in the option lists
  def clean_choices
    self.constraints = Array(constraints) & CONSTRAINTS.keys
    self.interests = Array(interests) & INTERESTS.keys
    self.foods = (foods || {}).to_h.select { |k, v| FOODS.key?(k) && FOOD_CHOICES.include?(v) }
  end
end
