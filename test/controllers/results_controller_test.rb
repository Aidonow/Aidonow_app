require "test_helper"

class ResultsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @tom = User.create!(username: "Tom", email: "tom@test.io", password: "secret123")
    @zoe = User.create!(username: "Zoe", email: "zoe@test.io", password: "secret123")
    # Sunday 14 Nov 2027 09:00 → Monday 15 Nov 2027 18:00
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: Time.zone.local(2027, 11, 14, 9), time_to: Time.zone.local(2027, 11, 15, 18))
    [@tom, @zoe].each { |u| @event.invitations.create!(user: u, status: "accepted") }
    @event.update_columns(vote_deadline: 1.hour.ago, suggestions_status: "ready") # vote closed
    @previous_builder = TripPlanGenerator.client_builder
    # By default the AI fails: the plan falls back to the day template
    TripPlanGenerator.client_builder = -> { FakeOpenAIClient.new(refusal: "no") }
  end

  teardown { TripPlanGenerator.client_builder = @previous_builder }

  # Opens the event page (it starts the plan), runs the plan job like the background worker would,
  # then opens the plan
  def get_result
    get event_path(@event)
    perform_enqueued_jobs
    get event_result_path(@event)
  end

  def rate(name, kind, user, stars, **attrs)
    @event.suggestions.create!(name: name, kind: kind, **attrs).votes.create!(user: user, rating: stars)
  end

  test "shows the plan day by day at the deadline, even if not everyone voted" do
    rate("Tate Modern", "activity", @tom, 5, emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
                                          content: "📍 On the river\n🎨 Matches culture")
    rate("Mezze Lane", "eat", @tom, 4, label: "Lebanese", price: "£", area: "Bankside")

    sign_in @zoe
    get_result

    assert_response :success
    assert_select "h1", "Plan decided!"
    assert_select ".results-subtitle", "3 people, 2 days, 1 night"
    texts = ->(selector) { css_select(selector).map { |el| el.text.strip } }
    assert_equal ["Sunday 14 November", "Monday 15 November"], texts.(".results-day-title")
    assert_equal %w[09:00 10:00 12:30 18:00], texts.(".plan-time strong"), "arrival, the 2 places, departure"
    assert_equal %w[Arrival Departure], texts.(".plan-edge-label")
    assert_equal ["Morning · Museum · Free · Bankside", "Lunch · Lebanese · £ · Bankside"], texts.(".plan-meta")
    assert_select ".plan-reasons li", 2
    assert_select ".plan-travel a[href*='travelmode=walking']", "🚶 Walking route"
    assert_select ".plan-free", 1 # nothing left for Monday
    assert_select ".plan-day.plan-tone-1 .results-day-title", "Monday 15 November"
    assert_select ".results-actions a[href='/']", 1
    # Path of the day: local wall times for plan_progress_controller.js, no simulated time outside ?now=
    assert_select "ol.plan-timeline[data-controller='plan-progress']", 2
    assert_equal %w[2027-11-14T09:00 2027-11-14T10:00 2027-11-14T12:30 2027-11-15T18:00],
                 css_select("[data-plan-progress-target='stop']").map { |el| el["data-start"] }
    assert_select "[data-plan-progress-now-value]", 0
  end

  test "saves the plan as the event's result once, even after refreshes" do
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    assert_difference -> { Result.count }, 1 do
      3.times { get_result }
    end

    content = @event.reload.result.content
    assert ResultPlanBuilder.snapshot?(content)
    assert_match "12:30 Lunch: Mezze Lane", content
    assert_select ".results-content", 0 # the saved copy isn't shown twice
    assert_nil @event.result.plan, "the AI failed: day template"
  end

  test "the AI plan: its times, durations, notes and travel, checked against the trip" do
    tate = rate("Tate Modern", "activity", @tom, 5, label: "Museum", area: "Bankside")
    mezze = rate("Mezze Lane", "eat", @tom, 4, label: "Lebanese", area: "Bankside")
    pub = rate("The Anchor", "eat", @tom, 4)
    plan = { days: [
               { date: "2027-11-14", steps: [
                 { suggestion_id: mezze.suggestion_id, start: "13:00", end: "14:15", note: "Usually open from noon", travel_to_next: "" },
                 { suggestion_id: tate.suggestion_id, start: "10:00", end: "12:30", note: "Usually opens 10:00", travel_to_next: "~5 min walk" },
                 { suggestion_id: 999_999, start: "16:00", end: "17:00", note: "invented", travel_to_next: "" }, # not in the list
                 { suggestion_id: tate.suggestion_id, start: "17:00", end: "18:00", note: "twice", travel_to_next: "" } # already planned
               ] },
               { date: "2027-11-15", steps: [
                 { suggestion_id: pub.suggestion_id, start: "19:00", end: "20:30", note: "after the return", travel_to_next: "" }
               ] }
             ],
             left_out: [{ suggestion_id: pub.suggestion_id, reason: "Closed on Mondays" }] }
    TripPlanGenerator.client_builder = -> { FakeOpenAIClient.new(answer: plan) }

    sign_in @zoe
    get event_path(@event) # starts the plan; the tracker shows the AI at work, step "Preparing plan" in progress
    assert_equal "generating", @event.reload.plan_status
    assert_select ".vote-tracker-title", "The AI is preparing your plan…"
    phrases = JSON.parse(css_select(".vote-tracker .ai-typing").first["data-typewriter-phrases-value"])
    assert_equal "Reading 3 places voted by the group", phrases.first
    assert_includes phrases, "Checking usual opening hours in London"
    assert_includes phrases, "Fitting everything between Sunday 09:00 and Monday 18:00"
    assert_select ".vote-step-active .vote-step-label", "Preparing plan"
    assert_select "a[href=?]", event_result_path(@event), 0 # no button yet

    get event_result_path(@event) # nor the page
    assert_redirected_to event_path(@event)
    assert_equal "The plan isn't ready yet.", flash[:notice]

    get_result
    texts = ->(selector) { css_select(selector).map { |el| el.text.strip } }
    times = css_select(".plan-row:not(.plan-edge) .plan-time").map { |t| t.text.split.join("-") }
    assert_equal %w[10:00-12:30 13:00-14:15], times, "sorted by time, invented and repeated steps dropped"
    assert_equal ["🕒 Usually opens 10:00", "🕒 Usually open from noon", "🕒 Closed on Mondays"], texts.(".plan-note")
    assert_select ".plan-travel a[href*='travelmode=walking']", "🚶 ~5 min walk"
    assert_select ".results-extras .results-step-name", "The Anchor" # 19:00 is after the 18:00 return
    assert_select ".results-unrated", /AI's estimate/
    assert_equal "done", @event.reload.plan_status
    assert_match "10:00-12:30 Tate Modern", @event.result.content

    get event_path(@event) # every step done, with the button
    assert_select ".vote-step-active", 0
    assert_select ".vote-step-done", EventsHelper::VOTE_STEPS.size
    assert_select "a[href=?]", event_result_path(@event), "LET'S GO !!!"
  end

  test "the plan is asked once, when the deadline job runs" do
    rate("Mezze Lane", "eat", @tom, 5)
    assert_enqueued_jobs 1, only: GenerateTripPlanJob do
      VoteDeadlineJob.perform_now(@event)
      VoteDeadlineJob.perform_now(@event)
    end
  end

  test "the last vote closes the vote and asks for the plan" do
    @event.update_columns(vote_deadline: 1.hour.from_now)
    rate("Mezze Lane", "eat", @tom, 5)
    [@lea, @tom, @zoe].each { |u| @event.preferences.create!(user: u) }
    assert_enqueued_jobs 1, only: GenerateTripPlanJob do
      [@lea, @tom, @zoe].each { |u| @event.submit_votes!(u) }
    end
  end

  test "saves nothing while the vote is open" do
    @event.update_columns(vote_deadline: 1.hour.from_now)
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    assert_no_difference -> { Result.count } do
      get_result
    end
  end

  test "the plan page stays closed while the vote is open" do
    @event.update_columns(vote_deadline: 1.hour.from_now)
    rate("Mezze Lane", "eat", @tom, 5)

    sign_in @lea
    get event_result_path(@event)
    assert_redirected_to event_path(@event)
  end

  test "a vote closed without any rating: no plan, no button, the last step stays open" do
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat")

    sign_in @lea
    get event_path(@event)
    assert_nil @event.reload.plan_status, "nothing to plan"
    assert_select ".vote-tracker-title", "Vote closed"
    assert_select ".vote-tracker .caption", /Nobody rated the suggestions/
    assert_select ".vote-step-active .vote-step-label", "Preparing plan"
    assert_select "a[href=?]", event_result_path(@event), 0
  end

  test "shows the AI itinerary when a result exists" do
    Result.create!(event: @event, content: "Day 1: lunch at Mezze Lane")

    sign_in @lea
    get event_result_path(@event)

    assert_select "h1", "Plan decided!"
    assert_select ".results-content", /lunch at Mezze Lane/
  end
end
