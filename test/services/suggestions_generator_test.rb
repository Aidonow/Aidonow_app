require "test_helper"

class SuggestionsGeneratorTest < ActiveSupport::TestCase
  ANSWER = [
    { kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£", area: "Bankside",
      reasons: ["🌱 Vegetarian options", "❤️ A favourite cuisine in the group"] },
    { kind: "activity", name: "Tate Modern", emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
      reasons: ["🎨 Modern art"] }
  ].freeze

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)
    @event.preferences.create!(user: @org, foods: { "lebanese" => "like", "japanese" => "avoid" },
                               interests: %w[culture], constraints: %w[kids],
                               budgets: "$", notes: "no spicy food")
    @client = FakeOpenAIClient.new(suggestions: ANSWER)
  end

  test "prompt has the city and the preferences, anonymously" do
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Destination: London"
    assert_includes prompt, "Likes: Lebanese | Interests: Culture | Constraints: With children"
    assert_includes prompt, "Budget: $ | Personal note: no spicy food"
    assert_includes prompt, "1 other person has not shared preferences yet"
    assert_no_match(/lea@test\.io|hugo/, prompt)
  end

  test "prompt summarises interests, the lowest budget and the notes for the group" do
    @event.preferences.create!(user: @guest, interests: %w[culture nature], budgets: "$$$", notes: "long walks")
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Culture (2) → museums"
    assert_includes prompt, "Nature (1) → parks"
    assert_includes prompt, "Lowest budget in the group, the limit for every place: $ ($0–20 per person, cheap"
    assert_includes prompt, "Hard constraints for every place: With children"
    assert_no_match(/avoid|Japanese/i, prompt, "\"I avoid\" was removed: the old choice is dropped")
    assert_includes prompt, "2 people wrote a personal note"
    assert_includes prompt, "Personal note: long walks"
  end

  test "food & drinks and activities styles reach the AI, counted for the group" do
    @event.preferences.find_by(user: @org).update!(eat_styles: %w[bar_pub takeaway], activity_styles: %w[museums])
    @event.preferences.create!(user: @guest, eat_styles: %w[bar_pub])
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "- Food & drinks wanted (people who chose it → what to look for):\n  - Bar / Pub (2) → bars and pubs"
    assert_includes prompt, "  - Take away (1) → take-away food"
    assert_includes prompt, "- Activities wanted (people who chose it → what to look for):\n  - Museums & galleries (1) → museums"
    assert_includes prompt, "Food & drinks: Bar / Pub, Take away | Activities: Museums & galleries"
    assert_match(/cover every chosen style/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  test "styles of a kind the organizer no longer wants are left out" do
    @event.preferences.find_by(user: @org).update!(eat_styles: %w[bar_pub], activity_styles: %w[museums])
    @event.update!(kinds: %w[activity])
    prompt = SuggestionsGenerator.new(@event.reload, client: @client).prompt
    assert_not_includes prompt, "Bar / Pub"
    assert_includes prompt, "Museums & galleries"
  end

  test "exact budgets reach the AI with their currency and replace the member's chip" do
    @event.preferences.find_by(user: @org).update!(budget_amount: 25, budget_currency: "EUR") # replaces the $ chip
    @event.preferences.create!(user: @guest, budgets: "$$")
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "- Lowest budget in the group, the limit for every place: 25 EUR per person (about $27, level $$: mid-range"
    assert_includes prompt, "Constraints: With children | Exact budget: 25 EUR | Personal note"
    assert_match(/lowest budget in the summary is a hard limit/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  test "an exact budget in another currency is the limit when it is the lowest" do
    @event.preferences.find_by(user: @org).update!(budgets: "$$$")
    @event.preferences.create!(user: @guest, budget_amount: 200_000, budget_currency: "VND")
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "- Lowest budget in the group, the limit for every place: 200 000 VND per person (about $8, level $: cheap"
    assert_equal 1, prompt.scan("Lowest budget").size
  end

  test "the system prompt names no diet or constraint: the AI must not invent them" do
    assert_no_match(/vegetarian|vegan|halal|dog|wheelchair|children/i, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Never add a diet, constraint or taste that nobody gave/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  test "a diet is a hard rule only when someone chose it, liked foods are counted" do
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_no_match(/Diets|vegetarian/i, prompt)
    assert_includes prompt, "- Liked foods (people who like it): Lebanese (1)"

    @event.preferences.create!(user: @guest, foods: { "vegetarian" => "like", "lebanese" => "like" })
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "- Diets, a hard rule for every restaurant (good dishes for them): Vegetarian"
    assert_includes prompt, "- Liked foods (people who like it): Lebanese (2)\n"
  end

  test "local cuisine is named after the destination" do
    @event.preferences.create!(user: @guest, foods: { "local" => "like" })
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Liked foods (people who like it): Lebanese (1), Local cuisine of London (1)"
    assert_includes prompt, "Likes: Local cuisine of London"
    assert_match(/Local cuisine means traditional dishes of the destination/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_equal "Local cuisine", @guest.preferences.new(event: nil).food_name_for_ai("local") # profile: no destination
  end

  test "custom interests typed with the + button reach the AI" do
    @event.preferences.create!(user: @guest, interests: %w[culture Street\ art])
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Street art (1) → places that fit \"Street art\""
  end

  test "system prompt tells the AI to follow notes, interests and budget, with real places only" do
    assert_match(/Personal notes are wishes/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/cover every interest/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Budget: the lowest budget/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/sure exist and are still open, under their exact official name/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Skip any place that may be closed, even temporarily/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Each describes what the place is known for/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Never just repeat a preference's name/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/leave out anything you are not sure of/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  def generator_for(from, to)
    @event.update!(time_from: Time.zone.parse(from), time_to: to && Time.zone.parse(to))
    SuggestionsGenerator.new(@event, client: @client)
  end

  test "a weekend gets 2 options per slot, depending on the hours" do
    generator = generator_for("2027-03-05 17:00", "2027-03-07 15:00") # Friday evening to Sunday afternoon
    prompt = generator.prompt
    assert_includes prompt, "- Friday 5 March: dinner\n"
    assert_includes prompt, "- Saturday 6 March: morning activity, lunch, afternoon activity, dinner\n"
    assert_includes prompt, "- Sunday 7 March: morning activity, lunch, afternoon activity\n"
    assert_includes prompt, "Suggest 8 restaurants (kind \"eat\") and 8 activities (kind \"activity\")"
  end

  test "a full day gets 4 restaurants and 4 activities" do
    generator = generator_for("2027-03-06 08:00", "2027-03-06 23:00")
    assert_equal [4, 4], [generator.count_for("eat"), generator.count_for("activity")]
  end

  test "without a return date the event lasts until the end of its first day" do
    generator = generator_for("2027-03-06 18:00", nil)
    assert_equal [2, 0], [generator.count_for("eat"), generator.count_for("activity")]
  end

  test "a short hangout gets the slot closest to its start" do
    generator = generator_for("2027-03-06 15:00", "2027-03-06 16:00")
    assert_includes generator.prompt, "- Saturday 6 March: afternoon activity\n"
    assert_equal [0, 2], [generator.count_for("eat"), generator.count_for("activity")]
  end

  test "a hangout gets 5 restaurants and 5 places by default, with its time instead of slots" do
    @event.update!(category: "hangout")
    generator = generator_for("2027-03-06 15:00", "2027-03-06 18:30")
    prompt = generator.prompt
    assert_equal [5, 5], [generator.count_for("eat"), generator.count_for("activity")]
    assert_includes prompt, "Hangout time: Saturday 6 March, from 15:00 to 18:30"
    assert_includes prompt, "Suggest 5 restaurants (kind \"eat\") and 5 activities (kind \"activity\")"
    assert_includes prompt, "unless a personal note asks for another number"
    assert_not_includes prompt, "Time slots to fill"
  end

  test "system prompt lets a personal note change the number of suggestions" do
    assert_match(/A personal note may ask for a different number/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/use the largest/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/more than #{SuggestionsGenerator::MAX_PER_KIND} of an asked kind/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  test "an event that only wants to eat: lunch and dinner slots, no activity" do
    @event.update!(kinds: %w[eat])
    generator = generator_for("2027-03-06 08:00", "2027-03-06 23:00")
    prompt = generator.prompt
    assert_equal [4, 0], [generator.count_for("eat"), generator.count_for("activity")]
    assert_includes prompt, "- Saturday 6 March: lunch, dinner\n"
    assert_includes prompt, "Suggest 4 restaurants (kind \"eat\"), unless a personal note asks for another number."
    assert_includes prompt, "No activities: the group only wants restaurants."
  end

  test "an event that only wants activities, even as a hangout" do
    @event.update!(kinds: %w[activity], category: "hangout")
    generator = generator_for("2027-03-06 15:00", "2027-03-06 18:30")
    assert_equal [0, 5], [generator.count_for("eat"), generator.count_for("activity")]
    assert_includes generator.prompt, "No restaurants: the group only wants activities."
  end

  test "a short event with only activities gets the closest activity slot" do
    @event.update!(kinds: %w[activity])
    generator = generator_for("2027-03-06 19:00", "2027-03-06 20:00") # dinner time, but no Eat
    assert_includes generator.prompt, "- Saturday 6 March: afternoon activity\n"
    assert_equal [0, 2], [generator.count_for("eat"), generator.count_for("activity")]
  end

  test "prompt works when nobody shared preferences" do
    @event.preferences.destroy_all
    assert_includes SuggestionsGenerator.new(@event, client: @client).prompt, "Nobody has shared preferences yet."
  end

  test "creates the suggestions returned by the AI and replaces the old ones" do
    old = @event.suggestions.create!(name: "Old place", kind: "eat")
    old.votes.create!(user: @guest, rating: 4)

    SuggestionsGenerator.new(@event, client: @client).call

    assert_equal ["Mezze Lane", "Tate Modern"], @event.suggestions.order(:id).pluck(:name)
    mezze = @event.suggestions.find_by(name: "Mezze Lane")
    assert_equal "eat", mezze.kind
    assert_equal ["🌱 Vegetarian options", "❤️ A favourite cuisine in the group"], mezze.reasons
    assert_equal 0, Vote.count
  end

  # Runs the generator with a fake Google Places
  def generate_with(finder)
    default = SuggestionsGenerator.photo_finder_builder
    SuggestionsGenerator.photo_finder_builder = -> { finder }
    SuggestionsGenerator.new(@event, client: @client).call
  ensure
    SuggestionsGenerator.photo_finder_builder = default
  end

  test "a place Google confirms gets its id, photo and position; one it can't check is kept as it is" do
    finder = FakePhotoFinder.new(
      { "Tate Modern, Bankside, London" => { place_id: "ChIJtate", photo_url: "https://lh3.example/tate.jpg",
                                             photo_attribution: "Jane Doe", latitude: 51.5076, longitude: -0.0994 } },
      destination: { latitude: 51.5072, longitude: -0.1276 }
    )
    generate_with(finder)

    assert_equal ["Mezze Lane, Bankside, London", "Tate Modern, Bankside, London"], finder.queries.sort
    tate = @event.suggestions.find_by(name: "Tate Modern")
    assert_equal "https://lh3.example/tate.jpg", tate.photo_url
    assert_equal "Jane Doe", tate.photo_attribution
    assert_equal [51.5076, -0.0994], [tate.latitude, tate.longitude]
    assert_includes tate.maps_url, "&query_place_id=ChIJtate"
    mezze = @event.suggestions.find_by(name: "Mezze Lane")
    assert_nil mezze.photo_url
    assert_nil mezze.latitude
    assert_not_includes mezze.maps_url, "query_place_id"
  end

  test "a place Google rejects is removed before the group sees it" do
    rejected = PlacePhotoFinder::Result.new(status: :rejected, reason: "not on Google Maps")
    many = ANSWER + [{ kind: "eat", name: "Ghost Diner", area: "Soho", reasons: [] }]
    @client = FakeOpenAIClient.new(suggestions: many)
    finder = FakePhotoFinder.new({ "Ghost Diner, Soho, London" => rejected })

    suggestions = generate_with(finder)

    assert_equal ["Mezze Lane", "Tate Modern"], suggestions.map(&:name).sort
    assert_not @event.suggestions.exists?(name: "Ghost Diner")
  end

  test "when Google rejects more than half the places, the destination is the problem: all are kept" do
    rejected = PlacePhotoFinder::Result.new(status: :rejected, reason: "Google found \"Somewhere else\"")
    finder = FakePhotoFinder.new({ "Mezze Lane, Bankside, London" => rejected, "Tate Modern, Bankside, London" => rejected })

    generate_with(finder)

    assert_equal 2, @event.suggestions.count
  end

  test "sends the model and a strict JSON schema" do
    SuggestionsGenerator.new(@event, client: @client).call
    request = @client.last_request
    assert_equal SuggestionsGenerator::MODEL, request[:model]
    assert_equal :json_schema, request.dig(:response_format, :type)
    assert request.dig(:response_format, :json_schema, :strict)
    assert_equal "system", request[:messages].first[:role]
  end

  test "a cut-off answer raises" do
    client = FakeOpenAIClient.new(suggestions: ANSWER, finish_reason: :length)
    assert_raises(SuggestionsGenerator::Error) { SuggestionsGenerator.new(@event, client: client).call }
  end

  test "an answer without any place is asked again once" do
    client = FakeOpenAIClient.new(answers: [{ suggestions: [] }, { suggestions: ANSWER }])
    SuggestionsGenerator.new(@event, client: client).call
    assert_equal 2, client.calls
    assert_equal ["Mezze Lane", "Tate Modern"], @event.suggestions.order(:id).pluck(:name)
  end

  test "two answers without any place raise and keep the old suggestions" do
    @event.suggestions.create!(name: "Old place", kind: "eat")
    client = FakeOpenAIClient.new(suggestions: [])
    assert_raises(SuggestionsGenerator::Error) { SuggestionsGenerator.new(@event, client: client).call }
    assert_equal 2, client.calls
    assert_equal ["Old place"], @event.suggestions.pluck(:name)
  end

  test "a refusal raises and keeps the old suggestions" do
    @event.suggestions.create!(name: "Old place", kind: "eat")
    client = FakeOpenAIClient.new(refusal: "I cannot help with that")
    assert_raises(SuggestionsGenerator::Error) { SuggestionsGenerator.new(@event, client: client).call }
    assert_equal ["Old place"], @event.suggestions.pluck(:name)
  end
end
