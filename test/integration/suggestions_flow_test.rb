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
    @tate = @event.suggestions.create!(name: "Tate Modern", kind: "visit", price: "Free")
  end

  test "the Eat tab opens on the first unrated restaurant, one card at a time" do
    sign_in @guest
    get event_suggestions_path(@event)
    assert_response :success
    assert_select ".vote-tab.active strong", "🍽️ Eat"
    assert_select ".vote-tab span", 0 # no counters in the tabs
    assert_select ".suggestion-card", 1
    assert_select ".suggestion-card h3", "Mezze Lane"
    assert_select ".suggestion-reasons li", 2
    assert_select ".flash-progress", /1\s*\/ 1/
    assert_select "a[data-swipe-target=next][href=?]", event_suggestions_path(@event, kind: "visit"), "Visits →"
    assert_select "a[data-swipe-target=previous]", 0
  end

  test "the Visit tab shows the visits, with the recap after the last one" do
    sign_in @guest
    get event_suggestions_path(@event, kind: "visit")
    assert_select ".vote-tab.active strong", "📍 Visit"
    assert_select ".suggestion-card h3", "Tate Modern"
    assert_select "a[data-swipe-target=next][href=?]", event_suggestions_path(@event, card: "recap")
  end

  test "once the restaurants are rated, the page opens on the visits" do
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event)
    assert_select ".vote-tab.active strong", "📍 Visit"
    assert_select ".suggestion-card h3", "Tate Modern"
  end

  test "rating the last restaurant goes to the visits, then the recap" do
    sign_in @guest
    post suggestion_votes_path(@mezze), params: { rating: 4 }
    assert_redirected_to event_suggestions_path(@event, kind: "visit", card: 1)

    post suggestion_votes_path(@tate), params: { rating: 2 }
    assert_redirected_to event_suggestions_path(@event, card: "recap")
  end

  test "rating moves to the next card of the same tab" do
    @event.suggestions.create!(name: "Borough Market", kind: "eat")
    sign_in @guest
    post suggestion_votes_path(@mezze), params: { rating: 4 }
    assert_redirected_to event_suggestions_path(@event, kind: "eat", card: 2)
  end

  test "the recap groups restaurants and visits, each card links back to its tab" do
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event, card: "recap")
    assert_select ".vote-tabs", 0 # no Eat / Visit bar on the recap
    assert_select "#recap_eat h2", /Restaurants.*1\/1 rated/m
    assert_select "#recap_visit h2", /Places to visit.*0\/1 rated/m
    assert_select "#recap_eat #suggestion_#{@mezze.id} .flash-recap-stars[aria-label=?]", "4 stars"
    assert_select "#recap_visit #suggestion_#{@tate.id} .status-no", "Not rated"
    assert_select "#recap_visit a.flash-recap-row[href=?]", event_suggestions_path(@event, kind: "visit", card: 1)
  end

  test "changing a rating once everything is rated goes back to the recap" do
    @tate.votes.create!(user: @guest, rating: 3)
    sign_in @guest
    post suggestion_votes_path(@mezze), params: { rating: 5 }
    assert_redirected_to event_suggestions_path(@event, card: "recap")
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

    get event_suggestions_path(@event, kind: "eat", card: 1)
    assert_select "#suggestion_#{@mezze.id} .star-btn", 5
    assert_select "#suggestion_#{@mezze.id} .star-btn.filled", 2
  end

  test "no group average anywhere, neither on the cards nor in the recap" do
    @mezze.votes.create!(user: @org, rating: 5)
    @mezze.votes.create!(user: @guest, rating: 4)
    sign_in @guest
    get event_suggestions_path(@event, kind: "eat", card: 1)
    assert_no_match(/4\.5|\d ratings/, css_select(".page").text)
    assert_select ".rating-summary", 0
    get event_suggestions_path(@event, card: "recap")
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
    assert_redirected_to event_suggestions_path(@event)
    assert_equal "ready", @event.reload.suggestions_status

    follow_redirect!
    assert_select ".suggestion-card h3", "Mezze Lane"
    assert_select "button", { text: /Ask the AI/, count: 0 }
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
