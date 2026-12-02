require "test_helper"

class SuggestionsGeneratorTest < ActiveSupport::TestCase
  ANSWER = [
    { kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£", area: "Bankside",
      reasons: ["🌱 Vegetarian options", "❤️ A favourite cuisine in the group"] },
    { kind: "visit", name: "Tate Modern", emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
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
    assert_includes prompt, "Likes: Lebanese | Avoids: Japanese | Interests: Culture | Constraints: With children"
    assert_includes prompt, "Budget: $ | Personal note: no spicy food"
    assert_includes prompt, "1 other person has not shared preferences yet"
    assert_no_match(/lea@test\.io|hugo/, prompt)
  end

  test "prompt summarises interests, the lowest budget and the notes for the group" do
    @event.preferences.create!(user: @guest, interests: %w[culture nature], budgets: "$$$", notes: "long walks")
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Culture (2) → museums"
    assert_includes prompt, "Nature (1) → parks"
    assert_includes prompt, "Group budget per meal or visit: $ (cheap"
    assert_includes prompt, "Hard constraints for every place: With children"
    assert_includes prompt, "Foods to avoid: Japanese"
    assert_includes prompt, "2 people wrote a personal note"
    assert_includes prompt, "Personal note: long walks"
  end

  test "custom interests typed with the + button reach the AI" do
    @event.preferences.create!(user: @guest, interests: %w[culture Street\ art])
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Street art (1) → places that fit \"Street art\""
  end

  test "system prompt tells the AI to follow notes, interests and budget" do
    assert_match(/Personal notes are wishes/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/cover every interest/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/Budget: stay within the group budget/, SuggestionsGenerator::SYSTEM_PROMPT)
  end

  def generator_for(from, to)
    @event.update!(time_from: Time.zone.parse(from), time_to: to && Time.zone.parse(to))
    SuggestionsGenerator.new(@event, client: @client)
  end

  test "a weekend gets 2 options per slot, depending on the hours" do
    generator = generator_for("2027-03-05 17:00", "2027-03-07 15:00") # Friday evening to Sunday afternoon
    prompt = generator.prompt
    assert_includes prompt, "- Friday 5 March: dinner\n"
    assert_includes prompt, "- Saturday 6 March: morning visit, lunch, afternoon visit, dinner\n"
    assert_includes prompt, "- Sunday 7 March: morning visit, lunch, afternoon visit\n"
    assert_includes prompt, "Suggest 8 restaurants (kind \"eat\") and 8 places to visit (kind \"visit\")"
  end

  test "a full day gets 4 restaurants and 4 visits" do
    generator = generator_for("2027-03-06 08:00", "2027-03-06 23:00")
    assert_equal [4, 4], [generator.count_for("eat"), generator.count_for("visit")]
  end

  test "without a return date the event lasts until the end of its first day" do
    generator = generator_for("2027-03-06 18:00", nil)
    assert_equal [2, 0], [generator.count_for("eat"), generator.count_for("visit")]
  end

  test "a short hangout gets the slot closest to its start" do
    generator = generator_for("2027-03-06 15:00", "2027-03-06 16:00")
    assert_includes generator.prompt, "- Saturday 6 March: afternoon visit\n"
    assert_equal [0, 2], [generator.count_for("eat"), generator.count_for("visit")]
  end

  test "a hangout gets 5 restaurants and 5 places by default, with its time instead of slots" do
    @event.update!(category: "hangout")
    generator = generator_for("2027-03-06 15:00", "2027-03-06 18:30")
    prompt = generator.prompt
    assert_equal [5, 5], [generator.count_for("eat"), generator.count_for("visit")]
    assert_includes prompt, "Hangout time: Saturday 6 March, from 15:00 to 18:30"
    assert_includes prompt, "Suggest 5 restaurants (kind \"eat\") and 5 places to visit (kind \"visit\")"
    assert_includes prompt, "unless a personal note asks for another number"
    assert_not_includes prompt, "Time slots to fill"
  end

  test "system prompt lets a personal note change the number of suggestions" do
    assert_match(/A personal note may ask for a different number/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/use the largest/, SuggestionsGenerator::SYSTEM_PROMPT)
    assert_match(/more than #{SuggestionsGenerator::MAX_PER_KIND} of each kind/, SuggestionsGenerator::SYSTEM_PROMPT)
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

  test "a refusal raises and keeps the old suggestions" do
    @event.suggestions.create!(name: "Old place", kind: "eat")
    client = FakeOpenAIClient.new(refusal: "I cannot help with that")
    assert_raises(SuggestionsGenerator::Error) { SuggestionsGenerator.new(@event, client: client).call }
    assert_equal ["Old place"], @event.suggestions.pluck(:name)
  end
end
