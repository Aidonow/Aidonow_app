class Preference < ApplicationRecord
  include RefreshesEventPages

  CONSTRAINTS = { "dog" => "🐶 Bringing my dog", "wheelchair" => "♿ Wheelchair access",
                  "kids" => "🧒 With children" }.freeze
  BUDGETS = %w[$ $$ $$$].freeze
  # Shown under each budget chip (per person, per meal or activity)
  BUDGET_RANGES = { "$" => "$0–20", "$$" => "$20–40", "$$$" => "> $40" }.freeze
  # Exact budget ("+" button): the main currencies of the world, code => "symbol name"
  CURRENCIES = {
    "USD" => "$ US dollar", "EUR" => "€ Euro", "GBP" => "£ British pound", "CHF" => "CHF Swiss franc",
    "CAD" => "C$ Canadian dollar", "AUD" => "A$ Australian dollar", "NZD" => "NZ$ New Zealand dollar",
    "JPY" => "¥ Japanese yen", "CNY" => "¥ Chinese yuan", "KRW" => "₩ South Korean won", "HKD" => "HK$ Hong Kong dollar",
    "SGD" => "S$ Singapore dollar", "THB" => "฿ Thai baht", "VND" => "₫ Vietnamese dong", "IDR" => "Rp Indonesian rupiah",
    "INR" => "₹ Indian rupee", "AED" => "AED UAE dirham", "TRY" => "₺ Turkish lira", "MAD" => "MAD Moroccan dirham",
    "ZAR" => "R South African rand", "EGP" => "E£ Egyptian pound", "MXN" => "MX$ Mexican peso", "BRL" => "R$ Brazilian real",
    "ARS" => "AR$ Argentine peso", "SEK" => "kr Swedish krona", "NOK" => "kr Norwegian krone", "DKK" => "kr Danish krone",
    "PLN" => "zł Polish złoty", "CZK" => "Kč Czech koruna", "HUF" => "Ft Hungarian forint"
  }.freeze
  BUDGET_AMOUNT_MAX = 9_999_999_999 # 10 digits, for currencies like VND or IDR
  # Rough value of 1 unit in US dollars (late 2025), only to find the lowest budget of a group
  # and its $ level — never shown as a price. Update now and then; volatile ones (ARS, TRY, EGP) drift fast.
  USD_RATES = {
    "USD" => 1.0, "EUR" => 1.08, "GBP" => 1.27, "CHF" => 1.13, "CAD" => 0.73, "AUD" => 0.66, "NZD" => 0.6,
    "JPY" => 0.0067, "CNY" => 0.14, "KRW" => 0.00073, "HKD" => 0.128, "SGD" => 0.75, "THB" => 0.029,
    "VND" => 0.00004, "IDR" => 0.000062, "INR" => 0.012, "AED" => 0.272, "TRY" => 0.029, "MAD" => 0.1,
    "ZAR" => 0.054, "EGP" => 0.02, "MXN" => 0.055, "BRL" => 0.18, "ARS" => 0.001, "SEK" => 0.095,
    "NOK" => 0.093, "DKK" => 0.145, "PLN" => 0.25, "CZK" => 0.043, "HUF" => 0.0027
  }.freeze
  # Highest price per person of each $ level, in US dollars ($$$ has no ceiling)
  BUDGET_CEILINGS_USD = { "$" => 20, "$$" => 40, "$$$" => Float::INFINITY }.freeze
  # Food chips: first the type of food, then cuisines of the world. Tap = "I like".
  # Each section shows its first 5 (FOOD_SHOWN); the "+" button adds the others or a typed one.
  FOOD_TYPES = { "fastfood" => "🍔 Fast food", "vegetarian" => "🌱 Vegetarian", "traditional" => "🍲 Traditional",
                 "Halal" => "🕌 Halal", "seafood" => "🦞 Seafood",
                 "vegan" => "🥗 Vegan", "pizzeria" => "🍕 Pizzeria", "kebab" => "🥙 Kebab", "tapas" => "🍤 Tapas",
                 "bbq" => "🍖 BBQ", "steakhouse" => "🥩 Steakhouse", "streetfood" => "🌯 Street food" }.freeze
  # "Local cuisine" = the destination's own cuisine, whatever the city
  FOOD_CUISINES = { "local" => "📍 Local cuisine", "italian" => "🍝 Italian", "french" => "🥐 French",
                    "japanese" => "🍣 Japanese", "mexican" => "🌮 Mexican",
                    "chinese" => "🥟 Chinese", "indian" => "🍛 Indian", "british" => "🥧 British",
                    "spanish" => "🥘 Spanish", "portuguese" => "🐟 Portuguese", "korean" => "🥢 Korean",
                    "vietnamese" => "🍜 Vietnamese", "thai" => "🌶️ Thai", "moroccan" => "🫖 Moroccan",
                    "lebanese" => "🧆 Lebanese" }.freeze
  FOOD_SHOWN = 5
  FOODS = FOOD_TYPES.merge(FOOD_CUISINES).freeze
  FOOD_CHOICES = %w[like].freeze
  INTERESTS = { "culture" => "🏛️ Culture", "nature" => "🌳 Nature", "foodie" => "🧀 Foodie",
                "terrace" => "☀️ Terrace", "nightlife" => "🌙 Nightlife", "shopping" => "🛍️ Shopping" }.freeze

  # Chosen per event (not in the profile): what kind of places to eat & drink, what kind of activities.
  # Fast food and street food are not styles: they are already food chips of the profile.
  EAT_STYLES = { "restaurant" => "🍽️ Restaurant", "brasserie" => "🥂 Brasserie / Bistro", "fine_dining" => "✨ Fine dining",
                 "cafe" => "🥐 Café & bakery", "brunch" => "🍳 Brunch", "takeaway" => "🥡 Take away",
                 "bar_pub" => "🍺 Bar / Pub", "cocktail_bar" => "🍸 Cocktail & wine bar",
                 "desserts" => "🍦 Desserts & ice cream" }.freeze
  ACTIVITY_STYLES = { "museums" => "🏛️ Museums & galleries", "landmarks" => "🏰 Landmarks & history",
                      "nature" => "🌳 Parks & nature", "viewpoints" => "🌅 Viewpoints", "walks" => "🚶 Walks & tours",
                      "shopping" => "🛍️ Shopping & markets", "shows" => "🎭 Shows & concerts",
                      "sports" => "⚽ Sports & outdoor", "games" => "🎳 Games & fun", "wellness" => "🧖 Wellness",
                      "workshops" => "🎨 Workshops & classes" }.freeze
  # Shown by default; "+" adds the others or a typed one (like the food chips)
  STYLES_SHOWN = { eat_styles: %w[restaurant takeaway bar_pub], activity_styles: %w[museums nature shopping] }.freeze
  # The style list for each kind of suggestion (see Event::KINDS)
  STYLES = { "eat" => [:eat_styles, EAT_STYLES], "activity" => [:activity_styles, ACTIVITY_STYLES] }.freeze

  belongs_to :user
  belongs_to :event, optional: true # no event = the user's profile (defaults for every trip)

  # Stored as JSON in string columns
  serialize :constraints, coder: JSON, type: Array
  serialize :interests,   coder: JSON, type: Array
  serialize :eat_styles,      coder: JSON, type: Array
  serialize :activity_styles, coder: JSON, type: Array
  serialize :foods,       coder: JSON, type: Hash # { "japanese" => "like", "Ramen" => "like" }

  before_validation :clean_choices
  after_commit :tell_organizer_everyone_is_ready, on: [:create, :update]

  validates :user_id, uniqueness: { scope: :event_id }

  scope :shared, -> { where(shared: true) }
  validates :budgets, inclusion: { in: BUDGETS }, allow_blank: true
  validates :budget_amount, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: BUDGET_AMOUNT_MAX },
                            allow_nil: true
  validates :budget_currency, inclusion: { in: CURRENCIES.keys }, if: :budget_amount

  # Readable details for the AI prompt (labels without emoji)
  def prompt_details
    label = ->(options, keys) { keys.map { |k| Preference.name_for(options, k) }.join(", ") }
    { "Likes" => liked_foods.map { |k| food_name_for_ai(k) }.join(", "),
      "Interests" => label.(INTERESTS, interests),
      "Food & drinks" => (label.(EAT_STYLES, eat_styles) if wants?("eat")),
      "Activities" => (label.(ACTIVITY_STYLES, activity_styles) if wants?("activity")),
      "Constraints" => label.(CONSTRAINTS, constraints),
      "Budget" => budgets, "Exact budget" => exact_budget, "Personal note" => notes }.compact_blank
  end

  # A food as the AI reads it: "Local cuisine of Paris" for an event, so the AI knows which cuisine is local
  def food_name_for_ai(key)
    name = Preference.name_for(FOODS, key)
    key == "local" && event&.destination.present? ? "#{name} of #{event.destination}" : name
  end

  CUSTOM_MAX = 5     # "+" button: extra values per section
  CUSTOM_LENGTH = 30

  # "🌳 Nature" for a known option, the typed text for a custom one
  def self.label_for(options, key) = options[key] || key
  # "Nature" (no emoji), for the AI prompt
  def self.name_for(options, key) = options[key] ? options[key].split(" ", 2).last : key

  # Values in this preference that were typed with the "+" button
  def custom(field, options) = Array(self[field].is_a?(Hash) ? self[field].keys : self[field]) - options.keys

  PROFILE_FIELDS = %w[foods interests budgets budget_amount budget_currency constraints].freeze

  def profile? = event_id.nil?

  # Start a trip preference from the user's profile
  def copy_profile(profile)
    assign_attributes(profile.slice(*PROFILE_FIELDS)) if profile
    self
  end

  # Styles only count for the kinds the organizer still wants (they can change them after)
  def wants?(kind) = event.nil? || event.wants?(kind)

  # "1 500 000 VND" — the maximum per person typed with the "+" button, nil without one
  def exact_budget = ("#{formatted_budget_amount} #{budget_currency}" if budget_amount)

  # This member's budget ceiling in US dollars (to compare budgets in different currencies), nil without a budget
  def budget_ceiling_usd
    return budget_amount * USD_RATES.fetch(budget_currency, 1.0) if budget_amount

    BUDGET_CEILINGS_USD[budgets]
  end

  # The $ level of a ceiling in US dollars
  def self.budget_level(usd) = BUDGET_CEILINGS_USD.find { |_, ceiling| usd <= ceiling }&.first || BUDGETS.last

  # "1 500 000": digits grouped by three, like the form shows them
  def formatted_budget_amount = budget_amount&.to_s&.gsub(/\B(?=(\d{3})+(?!\d))/, " ")

  # The form sends "1 500 000": keep the digits only ("-5" stays invalid)
  def budget_amount=(value)
    value = value.to_s.gsub(/[\s\u00A0\u202F.,]/, "") if value.is_a?(String)
    super(value.presence)
  end

  def liked_foods   = foods.select { |_, v| v == "like" }.keys

  private

  # The last member to share their profile: the organizer can launch the vote (not told if they shared last)
  def tell_organizer_everyone_is_ready
    return unless event && shared && (previously_new_record? || saved_change_to_shared?)
    return if user_id == event.user_id || event.vote_launched? || !event.all_profiles_shared?
    return if event.notifications.unread.exists?(user: event.user, kind: "everyone_ready")

    Notification.notify(event, "everyone_ready", to: event.user)
  end

  # Drop blanks from checkbox arrays and anything not in the option lists
  def clean_choices
    self.constraints = keep_choices(constraints, CONSTRAINTS)
    self.interests = keep_choices(interests, INTERESTS)
    self.budget_currency = budget_amount ? (budget_currency.presence || "USD") : nil
    self.budgets = nil if budget_amount # one budget: an exact amount replaces the $ chip
    self.eat_styles = keep_choices(eat_styles, EAT_STYLES)
    self.activity_styles = keep_choices(activity_styles, ACTIVITY_STYLES)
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
