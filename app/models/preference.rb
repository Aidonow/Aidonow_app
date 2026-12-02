class Preference < ApplicationRecord
  include RefreshesEventPages

  CONSTRAINTS = { "dog" => "🐶 Bringing my dog", "wheelchair" => "♿ Wheelchair access",
                  "kids" => "🧒 With children" }.freeze
  BUDGETS = %w[$ $$ $$$].freeze
  # Food chips: first the type of food, then cuisines of the world
  FOOD_TYPES = { "fastfood" => "🍔 Fast food", "vegetarian" => "🌱 Vegetarian", "traditional" => "🍲 Traditional", "Halal"=> "🕌 Halal", "vegan" => "🥗 Vegan", "pizzeria" => "🍕 Pizzeria","kebab" => "🥙 Kebab", "tapas" => "🍤 Tapas","bbq" => "🍖 BBQ",
                 "steakhouse" => "🥩 Steakhouse", "seafood" => "🦞 Seafood", "streetfood" => "🌯 Street food" }.freeze
  FOOD_CUISINES = { "french" => "🥐 French", "italian" => "🍝 Italian", "japanese" => "🍣 Japanese",
                    "chinese" => "🥟 Chinese", "korean" => "🥢 Korean", "indian" => "🍛 Indian",
                    "lebanese" => "🧆 Lebanese", "mexican" => "🌮 Mexican", "british" => "🥧 British" }.freeze
  FOODS = FOOD_TYPES.merge(FOOD_CUISINES).freeze
  FOOD_CHOICES = %w[like avoid].freeze
  INTERESTS = { "culture" => "🏛️ Culture", "nature" => "🌳 Nature", "foodie" => "🧀 Foodie",
                "terrace" => "☀️ Terrace", "nightlife" => "🌙 Nightlife", "shopping" => "🛍️ Shopping" }.freeze

  belongs_to :user
  belongs_to :event, optional: true # no event = the user's profile (defaults for every trip)

  # Stored as JSON in string columns
  serialize :constraints, coder: JSON, type: Array
  serialize :interests,   coder: JSON, type: Array
  serialize :foods,       coder: JSON, type: Hash # { "japanese" => "like", "korean" => "avoid" }

  before_validation :clean_choices

  validates :user_id, uniqueness: { scope: :event_id }
  validates :budgets, inclusion: { in: BUDGETS }, allow_blank: true

  # Readable details for the AI prompt (labels without emoji)
  def prompt_details
    label = ->(options, keys) { keys.map { |k| Preference.name_for(options, k) }.join(", ") }
    { "Likes" => label.(FOODS, liked_foods), "Avoids" => label.(FOODS, avoided_foods),
      "Interests" => label.(INTERESTS, interests), "Constraints" => label.(CONSTRAINTS, constraints),
      "Budget" => budgets, "Personal note" => notes }.compact_blank
  end

  CUSTOM_MAX = 5     # "+" button: extra values per section
  CUSTOM_LENGTH = 30

  # "🌳 Nature" for a known option, the typed text for a custom one
  def self.label_for(options, key) = options[key] || key
  # "Nature" (no emoji), for the AI prompt
  def self.name_for(options, key) = options[key] ? options[key].split(" ", 2).last : key

  # Values in this preference that were typed with the "+" button
  def custom(field, options) = Array(self[field].is_a?(Hash) ? self[field].keys : self[field]) - options.keys

  PROFILE_FIELDS = %w[foods interests budgets constraints].freeze

  def profile? = event_id.nil?

  # Start a trip preference from the user's profile
  def copy_profile(profile)
    assign_attributes(profile.slice(*PROFILE_FIELDS)) if profile
    self
  end

  def liked_foods   = foods.select { |_, v| v == "like" }.keys
  def avoided_foods = foods.select { |_, v| v == "avoid" }.keys

  private

  # Drop blanks from checkbox arrays and anything not in the option lists
  def clean_choices
    self.constraints = keep_choices(constraints, CONSTRAINTS)
    self.interests = keep_choices(interests, INTERESTS)
    food_keys = keep_choices((foods || {}).to_h.keys, FOODS)
    self.foods = (foods || {}).to_h.transform_keys { |k| clean_custom(k) || k }
                              .select { |k, v| food_keys.include?(k) && FOOD_CHOICES.include?(v) }
  end

  # Known options + up to CUSTOM_MAX values typed with the "+" button
  def keep_choices(values, options)
    values = Array(values).map(&:to_s)
    known = values & options.keys
    custom = (values - options.keys).filter_map { |v| clean_custom(v) }.uniq(&:downcase).first(CUSTOM_MAX)
    known + custom
  end

  def clean_custom(value)
    value.to_s.delete("[]").squish.first(CUSTOM_LENGTH).presence
  end
end
