require "test_helper"

class NotificationsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @hugo = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(title: "London weekend", destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @hugo)
    @event.preferences.create!(user: @org)
    @previous_builder = SuggestionsGenerator.client_builder
  end

  teardown { SuggestionsGenerator.client_builder = @previous_builder }

  def kinds(user) = user.notifications.order(:id).pluck(:kind)

  test "the last member to share tells the organizer, once" do
    @event.preferences.create!(user: @hugo)
    assert_equal ["everyone_ready"], kinds(@org)
    assert_empty kinds(@hugo)

    @event.preferences.find_by(user: @hugo).update!(shared: false)
    @event.preferences.find_by(user: @hugo).update!(shared: true) # still unread: not twice
    assert_equal ["everyone_ready"], kinds(@org)
  end

  test "the organizer sharing last is not told" do
    event = @org.events.create!(destination: "Paris", category: "trip", time_from: 3.days.from_now)
    event.invitations.create!(user: @hugo)
    event.preferences.create!(user: @hugo)
    event.preferences.create!(user: @org)
    assert_empty @org.notifications.where(event: event)
  end

  test "launching the vote tells the guests, the suggestions tell everyone" do
    @event.preferences.create!(user: @hugo)
    perform_enqueued_jobs(only: GenerateSuggestionsJob) { @event.launch_vote!(24) }
    assert_equal %w[vote_launched suggestions_ready], kinds(@hugo)
    assert_equal %w[everyone_ready suggestions_ready], kinds(@org)
  end

  test "an AI failure only tells the organizer" do
    SuggestionsGenerator.client_builder = -> { FakeOpenAIClient.new(refusal: "no") }
    @event.preferences.create!(user: @hugo)
    perform_enqueued_jobs(only: GenerateSuggestionsJob) { @event.launch_vote!(24) }
    assert_includes kinds(@org), "suggestions_failed"
    assert_not_includes kinds(@hugo), "suggestions_failed"
  end

  test "the last voter closes the vote: the others are told, then everyone gets the plan" do
    @event.preferences.create!(user: @hugo)
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    mezze.votes.create!(user: @org, rating: 4)
    mezze.votes.create!(user: @hugo, rating: 5)
    @event.submit_votes!(@org)
    perform_enqueued_jobs(only: GenerateTripPlanJob) { @event.submit_votes!(@hugo) }

    assert_equal %w[everyone_ready vote_closed plan_ready], kinds(@org)
    assert_equal %w[plan_ready], kinds(@hugo) # Hugo closed the vote himself
  end

  test "unread notifications pop up at the visit and link to their step; shown once, then read" do
    n = Notification.create!(user: @hugo, event: @event, kind: "suggestions_ready")
    Notification.create!(user: @org, event: @event, kind: "plan_ready") # someone else's
    sign_in @hugo
    get root_path
    assert_select "#toasts a.app-toast[href=?]", event_suggestions_path(@event) do
      assert_select ".app-toast-title", "London weekend"
      assert_select ".app-toast-text", "Suggestions are ready: vote now!"
    end
    assert_select "#toasts a.app-toast[data-toast-read-url-value=?]", read_notification_path(n)
    assert_select "#toasts a.app-toast", 1

    patch read_notification_path(n)
    assert_response :no_content
    assert n.reload.read_at
    get root_path
    assert_select "#toasts a.app-toast", 0
  end

  test "nobody can mark someone else's notification" do
    n = Notification.create!(user: @org, event: @event, kind: "plan_ready")
    sign_in @hugo
    patch read_notification_path(n)
    assert_response :not_found
    assert_nil n.reload.read_at
  end

  test "flash messages are app-style pop-ups, and the confirm window is in the page" do
    @event.preferences.create!(user: @hugo)
    sign_in @org
    patch launch_vote_event_path(@event), params: { hours: 24 }
    follow_redirect!
    assert_select "#toasts .app-toast.app-toast-ok .app-toast-text", /The vote is open/
    assert_select "dialog#confirm-dialog button[value=confirm]"
  end
end
