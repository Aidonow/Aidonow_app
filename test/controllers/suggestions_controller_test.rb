require "test_helper"

class SuggestionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.update_columns(vote_deadline: 1.day.from_now, suggestions_status: "ready") # vote open
    @event.preferences.create!(user: @lea)
    @tate  = @event.suggestions.create!(name: "Tate Modern", kind: "visit")
    @mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat",
                                        content: "🥗 Vegetarian\n💶 In budget\n📍 Bankside")
    @dosa  = @event.suggestions.create!(name: "Dosa Club", kind: "eat")
    sign_in @lea
  end

  def card_names
    css_select(".deck-card .card-title-sm").map { |el| el.text.strip }
  end

  test "one deck: the restaurants then the places to visit" do
    get event_suggestions_path(@event)

    assert_response :success
    assert_equal ["Mezze Lane", "Dosa Club", "Tate Modern"], card_names
    assert_select ".vote-tabs", 0
    assert_select ".deck-card .star-btn", 15
    assert_select ".deck-end", 1
  end

  test "a card shows 2 reasons, the rest behind '+ more'" do
    get event_suggestions_path(@event)

    assert_select "#suggestion_#{@mezze.id} .deck-card-body > .suggestion-reasons li", 2
    assert_select "#suggestion_#{@mezze.id} .suggestion-more li", 1
  end

  test "the deck only has the cards not rated yet" do
    @mezze.votes.create!(user: @lea, rating: 4)
    get event_suggestions_path(@event)

    assert_equal ["Dosa Club", "Tate Modern"], card_names
    assert_select ".deck-progress strong", "1"
  end

  test "the recap shows once everything is rated, with the submit button" do
    [@mezze, @dosa, @tate].each { |s| s.votes.create!(user: @lea, rating: 3) }
    get event_suggestions_path(@event)

    assert_select ".deck", 0
    assert_select ".flash-recap li", 3
    assert_select ".flash-recap-actions button", "Submit my votes"
  end

  test "the recap on demand, with a link to rate the rest" do
    get event_suggestions_path(@event, view: "recap")

    assert_select ".deck", 0
    assert_select ".flash-recap-row[href=?]", event_suggestions_path(@event, start: @tate.id)
    assert_select ".flash-recap-actions a", "Rate the rest (0/3)"
  end

  test "start opens just that card, to change its stars" do
    @tate.votes.create!(user: @lea, rating: 2)
    get event_suggestions_path(@event, start: @tate.id)

    assert_equal ["Tate Modern"], card_names
    assert_select ".deck-card .star-btn.filled", 2
    assert_select ".deck-end h2", "Rating saved"
  end

  test "once the votes are submitted, only the recap" do
    @event.preferences.find_by(user: @lea).update!(voted_at: Time.current)
    get event_suggestions_path(@event, start: @tate.id)

    assert_select ".deck", 0
    assert_select "a.flash-recap-row", 0
    assert_select ".flash-recap-actions a", "✓ Your votes are in · Back to the trip"
  end
end
