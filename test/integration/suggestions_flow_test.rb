require "test_helper"

class SuggestionsFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @outsider = User.create!(username: "Max", email: "max@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)
    @mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat", emoji: "🧆", label: "Lebanese",
                                        price: "£", area: "Bankside",
                                        content: "📍 200 m from Tate Modern\n🌱 Vegetarian options")
    @tate = @event.suggestions.create!(name: "Tate Modern", kind: "activity", price: "Free")
  end

  test "one deck, the restaurants then the activities, one card on top" do
    sign_in @guest
    get event_suggestions_path(@event)
    assert_response :success
    assert_select ".vote-tabs", 0 # no Eat / Activity tabs any more
    assert_equal ["Mezze Lane", "Tate Modern"], css_select(".deck-card h3").map { |el| el.text.strip }
    assert_select "#suggestion_#{@mezze.id} .suggestion-kind", "Restaurant"
    assert_select "#suggestion_#{@tate.id} .suggestion-kind", "Activity"
    assert_select "#suggestion_#{@mezze.id} .suggestion-reasons li", 2
    assert_select ".deck-progress", /0\s*\/ 2 rated/
  end

  test "once the restaurants are rated, the deck starts with the activities" do
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event)
    assert_equal ["Tate Modern"], css_select(".deck-card h3").map { |el| el.text.strip }
  end

  test "without JavaScript, rating goes back to the deck, then the recap" do
    sign_in @guest
    post suggestion_votes_path(@mezze), params: { rating: 4 }
    assert_redirected_to event_suggestions_path(@event)
    follow_redirect!
    assert_select ".deck-card h3", "Tate Modern"

    post suggestion_votes_path(@tate), params: { rating: 2 }
    follow_redirect!
    assert_select ".deck", 0
    assert_select ".flash-recap li", 2
  end

  test "the recap groups restaurants and activities, each card links to itself" do
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event, view: "recap")
    assert_select ".vote-tabs", 0
    assert_select "#recap_eat h2", /Restaurants.*1\/1 rated/m
    assert_select "#recap_activity h2", /Activities.*0\/1 rated/m
    assert_select "#recap_eat #suggestion_#{@mezze.id} .flash-recap-stars[aria-label=?]", "4 stars"
    assert_select "#recap_activity #suggestion_#{@tate.id} .status-no", "Not rated"
    assert_select "#recap_activity a.flash-recap-row[href=?]", event_suggestions_path(@event, start: @tate.id)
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

    get event_suggestions_path(@event, start: @mezze.id)
    assert_select "#suggestion_#{@mezze.id} .star-btn", 5
    assert_select "#suggestion_#{@mezze.id} .star-btn.filled", 2
  end

  test "no group average anywhere, neither on the cards nor in the recap" do
    @mezze.votes.create!(user: @org, rating: 5)
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event, start: @mezze.id)
    assert_no_match(/4\.5|\d ratings/, css_select(".page").text)
    assert_select ".rating-summary", 0
    get event_suggestions_path(@event, view: "recap")
    assert_no_match(/4\.5|\d ratings/, css_select(".page").text)
    assert_select "#suggestion_#{@mezze.id} .flash-recap-stars[aria-label=?]", "4 stars" # only my own stars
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
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)

    answer = [{ kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£",
                area: "Bankside", reasons: ["🌱 Vegetarian options"] }]
    @previous_builder = SuggestionsGenerator.client_builder
    SuggestionsGenerator.client_builder = -> { FakeOpenAIClient.new(suggestions: answer) }
  end

  teardown { SuggestionsGenerator.client_builder = @previous_builder }

  test "the job creates the suggestions; no Ask the AI button on the page" do
    sign_in @org
    get event_suggestions_path(@event)
    assert_select "button", { text: /Ask the AI|Get suggestions/, count: 0 }

    perform_enqueued_jobs do
      post event_suggestions_path(@event)
    end
    assert_redirected_to event_path(@event)
    assert_equal "ready", @event.reload.suggestions_status

    get event_suggestions_path(@event)
    assert_select ".deck-card h3", "Mezze Lane"
    assert_select "button", { text: /Ask the AI/, count: 0 }
  end

  test "while the AI works, the page says so" do
    sign_in @org
    post event_suggestions_path(@event)
    assert_enqueued_jobs 1, only: GenerateSuggestionsJob
    assert_redirected_to event_path(@event)
    get event_suggestions_path(@event)
    assert_select ".ai-panel", /The AI is reading everyone’s preferences/
  end

  test "an AI error marks the generation as failed" do
    SuggestionsGenerator.client_builder = -> { FakeOpenAIClient.new(refusal: "I cannot help with that") }
    sign_in @org
    perform_enqueued_jobs { post event_suggestions_path(@event) }
    assert_equal "failed", @event.reload.suggestions_status
    get event_suggestions_path(@event)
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
