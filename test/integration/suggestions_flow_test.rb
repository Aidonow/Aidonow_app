require "test_helper"

class SuggestionsFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(email: "lea@test.io", password: "secret123")
    @guest = User.create!(email: "hugo@test.io", password: "secret123")
    @outsider = User.create!(email: "max@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)
    @mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat", emoji: "🧆", label: "Lebanese",
                                        price: "£", area: "Bankside",
                                        content: "📍 200 m from Tate Modern\n🌱 Vegetarian options")
    @tate = @event.suggestions.create!(name: "Tate Modern", kind: "visit", price: "Free")
  end

  test "participant sees the eat tab by default, visit tab on demand" do
    sign_in @guest
    get event_suggestions_path(@event)
    assert_response :success
    assert_select ".vote-tab.active strong", "🍽️ Eat (1)"
    assert_select ".suggestion-card h3", "Mezze Lane"
    assert_select ".suggestion-reasons li", 2
    assert_select ".suggestion-card", 1

    get event_suggestions_path(@event, kind: "visit")
    assert_select ".suggestion-card h3", "Tate Modern"
  end

  test "outsider cannot see suggestions or vote" do
    sign_in @outsider
    get event_suggestions_path(@event)
    assert_redirected_to root_path

    assert_no_difference "Vote.count" do
      post suggestion_votes_path(@mezze), params: { rating: 5 }
    end
  end

  test "rating twice changes the stars instead of adding a vote" do
    sign_in @guest
    assert_difference "Vote.count", 1 do
      post suggestion_votes_path(@mezze), params: { rating: 5 }
    end
    assert_equal 5, @mezze.votes.last.rating

    assert_no_difference "Vote.count" do
      post suggestion_votes_path(@mezze), params: { rating: 2 }
    end
    assert_equal 2, @mezze.votes.last.rating

    follow_redirect!
    assert_select "#suggestion_#{@mezze.id} .star-btn", 5
    assert_select "#suggestion_#{@mezze.id} .star-btn.filled", 2
    assert_select ".vote-tab.active span", "Your votes: 1/1"
  end

  test "the card shows the group's average rating" do
    @mezze.votes.create!(user: @org, rating: 5)
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event)
    assert_select "#suggestion_#{@mezze.id} .rating-summary", /4\.5.*2 ratings/m
  end

  test "the card shows the place photo when there is one" do
    @mezze.update!(photo_url: "https://photos.test/mezze.jpg")
    sign_in @guest
    get event_suggestions_path(@event)
    assert_select "#suggestion_#{@mezze.id} img.suggestion-photo[src='https://photos.test/mezze.jpg']"
    assert_select "#suggestion_#{@mezze.id} .suggestion-emoji", "🧆"
  end

  test "vote via turbo stream replaces the card and the tabs" do
    sign_in @guest
    post suggestion_votes_path(@mezze), params: { rating: 3 }, as: :turbo_stream
    assert_response :success
    assert_match "turbo-stream action=\"replace\" target=\"suggestion_#{@mezze.id}\"", response.body
    assert_match "suggestion_tabs", response.body
  end

  test "ratings outside 1-5 are rejected" do
    sign_in @guest
    assert_no_difference "Vote.count" do
      post suggestion_votes_path(@mezze), params: { rating: 6 }
      post suggestion_votes_path(@mezze), params: { rating: 0 }
      post suggestion_votes_path(@mezze), params: { rating: "maybe" }
    end
  end
end

class SuggestionsGenerationTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @org = User.create!(email: "lea@test.io", password: "secret123")
    @guest = User.create!(email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)

    answer = [{ kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£",
                area: "Bankside", reasons: ["🌱 Vegetarian options"] }]
    @previous_builder = SuggestionsGenerator.client_builder
    SuggestionsGenerator.client_builder = -> { FakeOpenAIClient.new(suggestions: answer) }
  end

  teardown { SuggestionsGenerator.client_builder = @previous_builder }

  test "organizer asks the AI, the job creates the suggestions" do
    sign_in @org
    get event_suggestions_path(@event)
    assert_select "button", "✨ Get suggestions from the AI"

    perform_enqueued_jobs do
      post event_suggestions_path(@event)
    end
    assert_redirected_to event_suggestions_path(@event)
    assert_equal "ready", @event.reload.suggestions_status

    follow_redirect!
    assert_select ".suggestion-card h3", "Mezze Lane"
    assert_select "button", "✨ Ask the AI again"
  end

  test "while the AI works, the page says so" do
    sign_in @org
    post event_suggestions_path(@event)
    assert_enqueued_jobs 1, only: GenerateSuggestionsJob
    follow_redirect!
    assert_select ".ai-panel", /The AI is reading everyone’s preferences/
  end

  test "an AI error marks the generation as failed" do
    SuggestionsGenerator.client_builder = -> { FakeOpenAIClient.new(refusal: "I cannot help with that") }
    sign_in @org
    perform_enqueued_jobs { post event_suggestions_path(@event) }
    assert_equal "failed", @event.reload.suggestions_status
    follow_redirect!
    assert_select ".note", /could not prepare suggestions/
  end

  test "guests cannot ask the AI" do
    sign_in @guest
    get event_suggestions_path(@event)
    assert_select "button", text: /Get suggestions/, count: 0
    post event_suggestions_path(@event)
    assert_no_enqueued_jobs
    assert_nil @event.reload.suggestions_status
  end
end
