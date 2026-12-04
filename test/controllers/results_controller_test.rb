require "test_helper"

class ResultsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @tom = User.create!(username: "Tom", email: "tom@test.io", password: "secret123")
    @zoe = User.create!(username: "Zoe", email: "zoe@test.io", password: "secret123")
    # Sunday 14 Nov 2027 09:00 → Monday 15 Nov 2027 18:00
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: Time.zone.local(2027, 11, 14, 9), time_to: Time.zone.local(2027, 11, 15, 18))
    [@tom, @zoe].each { |u| @event.invitations.create!(user: u, status: "accepted") }
    @event.update_columns(vote_deadline: 1.hour.ago, suggestions_status: "ready") # vote closed
  end

  def rate(name, kind, user, stars, **attrs)
    @event.suggestions.create!(name: name, kind: kind, **attrs).votes.create!(user: user, rating: stars)
  end

  test "shows the plan day by day at the deadline, even if not everyone voted" do
    rate("Tate Modern", "activity", @tom, 5, emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
                                          content: "📍 On the river\n🎨 Matches culture")
    rate("Mezze Lane", "eat", @tom, 4, label: "Lebanese", price: "£", area: "Bankside")

    sign_in @zoe
    get event_result_path(@event)

    assert_response :success
    assert_select "h1", "Plan decided!"
    assert_select ".results-subtitle", "3 people, 2 days, 1 night"
    texts = ->(selector) { css_select(selector).map { |el| el.text.strip } }
    assert_equal ["Sunday 14 November", "Monday 15 November"], texts.(".results-day-title")
    assert_equal %w[10:00 12:30], texts.(".results-step-time")
    assert_equal ["Morning: Museum, Free, Bankside", "Lunch: Lebanese, £, Bankside"], texts.(".results-step-meta")
    assert_select ".results-step-desc li", 2
    assert_select ".results-travel a[href*='travelmode=walking']", "🚶 Walking route"
    assert_select ".results-day-empty", 1 # nothing left for Monday
    assert_select ".results-note div", ["Arrival: Sunday 14 November, 09:00", "Return: Monday 15 November, 18:00"].first
    assert_select ".results-step-tie", 0
    assert_select ".results-actions a[href='/']", 1
  end

  test "saves the plan as the event's result once, even after refreshes" do
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    assert_difference -> { Result.count }, 1 do
      3.times { get event_result_path(@event) }
    end

    content = @event.reload.result.content
    assert ResultPlanBuilder.snapshot?(content)
    assert_match "12:30 Lunch: Mezze Lane", content
    assert_select ".results-content", 0 # the saved copy isn't shown twice
  end

  test "saves nothing while the vote is open" do
    @event.update_columns(vote_deadline: 1.hour.from_now)
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    assert_no_difference -> { Result.count } do
      get event_result_path(@event)
    end
  end

  test "waits while the vote is open" do
    @event.update_columns(vote_deadline: 1.hour.from_now)
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    get event_result_path(@event)

    assert_select "h1", "Not decided yet"
    assert_select ".results-empty h3", "Vote in progress"
    assert_select ".results-actions", 0
  end

  test "says so when the vote closed without any rating" do
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat")

    sign_in @lea
    get event_result_path(@event)

    assert_select ".results-empty h3", "No votes yet"
  end

  test "shows the AI itinerary when a result exists" do
    Result.create!(event: @event, content: "Day 1: lunch at Mezze Lane")

    sign_in @lea
    get event_result_path(@event)

    assert_select "h1", "Plan decided!"
    assert_select ".results-content", /lunch at Mezze Lane/
  end
end
