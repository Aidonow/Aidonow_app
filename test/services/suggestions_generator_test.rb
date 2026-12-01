require "test_helper"

class SuggestionsGeneratorTest < ActiveSupport::TestCase
  class FakePhotoFinder
    attr_reader :queries

    def initialize(photos) = (@photos = photos; @queries = [])
    def enabled? = true

    def find(query)
      @queries << query
      @photos[query]
    end
  end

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
                               interests: %w[culture], constraints: %w[kids],
                               budgets: "€", notes: "no spicy food")
    @client = FakeOpenAIClient.new(suggestions: ANSWER)
  end

  test "prompt has the city and the preferences, anonymously" do
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Destination: London"
    assert_includes prompt, "Likes: Lebanese | Avoids: Japanese | Interests: Culture | Constraints: With children"
    assert_includes prompt, "Budget: € | Personal note: no spicy food"
    assert_includes prompt, "1 other person has not shared preferences yet"
    assert_no_match(/lea@test\.io|hugo/, prompt)
  end

  test "prompt summarises interests, the lowest budget and the notes for the group" do
    @event.preferences.create!(user: @guest, interests: %w[culture nature], budgets: "€€€", notes: "long walks")
    prompt = SuggestionsGenerator.new(@event, client: @client).prompt
    assert_includes prompt, "Culture (2) → museums"
    assert_includes prompt, "Nature (1) → parks"
    assert_includes prompt, "Group budget per meal or visit: € (cheap"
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

  test "adds a photo to each suggestion when the photo finder finds one" do
    finder = FakePhotoFinder.new("Mezze Lane, Bankside, London" => "https://photos.test/mezze.jpg")
    SuggestionsGenerator.new(@event, client: @client, photo_finder: finder).call

    assert_equal "https://photos.test/mezze.jpg", @event.suggestions.find_by(name: "Mezze Lane").photo_url
    assert_nil @event.suggestions.find_by(name: "Tate Modern").photo_url
    assert_equal ["Mezze Lane, Bankside, London", "Tate Modern, Bankside, London"], finder.queries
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
