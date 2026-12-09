require "test_helper"

# When the AI job dies on the way (server restart, crash), its status stays "generating":
# after Event::AI_STALE_AFTER the page stops waiting.
class AiStuckTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @event = @lea.events.create!(destination: "London", category: "trip", time_from: 3.days.from_now)
    @event.preferences.create!(user: @lea)
    sign_in @lea
  end

  test "suggestions still generating after 5 min: shown as failed, with Try again" do
    @event.update_columns(vote_deadline: 1.day.from_now, suggestions_status: "generating", suggestions_started_at: 1.minute.ago)
    get event_path(@event)
    assert_select ".vote-tracker-title", "The AI is preparing the suggestions…"
    assert_select "form[action=?]", event_suggestions_path(@event), 0

    @event.update_columns(suggestions_started_at: 6.minutes.ago)
    get event_path(@event)
    assert_select ".vote-tracker-title", "The AI couldn’t finish"
    assert_select "form[action=?] button", event_suggestions_path(@event), "Try again"
    assert_select ".vote-tracker .ai-typing", 0, "no steps typing while it has failed"

    assert_enqueued_jobs 1, only: GenerateSuggestionsJob do
      post event_suggestions_path(@event)
    end
    assert @event.reload.generating_suggestions?
    assert_in_delta Time.current, @event.suggestions_started_at, 5
  end

  test "suggestions done without any place (older empty answers): shown as failed, with Try again" do
    @event.update_columns(vote_deadline: 1.day.from_now, suggestions_status: "ready", suggestions_started_at: 1.minute.ago)
    get event_path(@event)
    assert_select ".vote-tracker-title", "The AI couldn’t finish"
    assert_select "form[action=?] button", event_suggestions_path(@event), "Try again"
    assert_select ".vote-tracker .ai-typing", 0, "no steps typing while it has failed"
  end

  test "plan still generating after 5 min: opening the trip starts it again" do
    @event.update_columns(vote_deadline: 1.hour.ago, suggestions_status: "ready",
                          plan_status: "generating", plan_started_at: 1.minute.ago)
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat").votes.create!(user: @lea, rating: 5)

    assert_no_enqueued_jobs(only: GenerateTripPlanJob) { get event_path(@event) }

    @event.update_columns(plan_started_at: 6.minutes.ago)
    assert_enqueued_jobs 1, only: GenerateTripPlanJob do
      get event_path(@event)
      get event_path(@event) # once only
    end
    assert_in_delta Time.current, @event.reload.plan_started_at, 5
  end

  test "an AI call gives up after 90 s and 1 retry" do
    client = OpenAI::Client.new(api_key: "test", **Event::AI_CLIENT)
    assert_equal 90, client.timeout
    assert_equal 1, client.max_retries
  end
end
