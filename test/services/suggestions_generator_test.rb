require "test_helper"

class SuggestionsGeneratorTest < ActiveSupport::TestCase
  ANSWER = [
    { kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£", area: "Bankside",
      reasons: ["🌱 Vegetarian options", "❤️ A favourite cuisine in the group"] },
    { kind: "visit", name: "Tate Modern", emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
      reasons: ["🎨 Modern art"] }
  ].freeze

  setup do
    @org = User.create!(email: "lea@test.io", password: "secret123")
    @guest = User.create!(email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)
    @event.preferences.create!(user: @org, foods: { "lebanese" => "like", "japanese" => "avoid" },
                               interests: %w[culture], constraints: %w[vegetarian],
                               budgets: "£", notes: "no spicy food")
    @client = FakeOpenAIClient.new(suggestions: ANSWER)
  end

  test "prompt has the city and the preferences, anonymously" do
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Destination: London"
    assert_includes prompt, "Likes: Lebanese | Avoids: Japanese | Interests: Culture | Constraints: Vegetarian"
    assert_includes prompt, "Budget: £ | Notes: no spicy food"
    assert_includes prompt, "1 other person has not shared preferences yet"
    assert_no_match(/lea@test\.io|hugo/, prompt)
  end

  test "prompt works when nobody shared preferences" do
    @event.preferences.destroy_all
    assert_includes SuggestionsGenerator.new(@event, client: @client).prompt, "Nobody has shared preferences yet."
  end

  test "creates the suggestions returned by the AI and replaces the old ones" do
    old = @event.suggestions.create!(name: "Old place", kind: "eat")
    old.votes.create!(user: @guest, rating: 2)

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
