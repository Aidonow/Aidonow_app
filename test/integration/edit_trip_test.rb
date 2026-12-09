require "test_helper"

class EditTripTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest, status: "accepted")
  end

  test "organizer sees the pencil, edits and saves" do
    sign_in @org
    get event_path(@event)
    assert_select "a.btn-icon[href=?] i.fa-pen", edit_event_path(@event)

    get edit_event_path(@event)
    assert_select "input[name='event[destination]'][value=London]"

    patch event_path(@event), params: { event: { destination: "Brighton", title: "" } }
    assert_redirected_to event_path(@event)
    assert_equal "Brighton", @event.reload.destination
    assert_equal "Brighton", @event.title, "blank title falls back to the destination"

    patch event_path(@event), params: { event: { time_to: 1.day.ago } }
    assert_response :unprocessable_entity
  end

  test "unchecking both Eat and Activity is refused" do
    sign_in @org
    patch event_path(@event), params: { event: { kinds: [""] } }
    assert_response :unprocessable_entity
    assert_select ".invalid-feedback", /pick at least one/
    assert_equal %w[eat activity], @event.reload.kinds
  end

  test "guest has no pencil and cannot edit" do
    sign_in @guest
    get event_path(@event)
    assert_select "a.btn-icon", 0
    get edit_event_path(@event)
    assert_redirected_to root_path
    patch event_path(@event), params: { event: { destination: "Paris" } }
    assert_equal "London", @event.reload.destination
  end

  test "once the vote is launched, the trip is locked" do
    @event.update_columns(vote_deadline: 12.hours.from_now)
    sign_in @org
    get event_path(@event)
    assert_select "a[href=?]", edit_event_path(@event), 0
    assert_select ".btn-icon i.fa-lock"

    get edit_event_path(@event)
    assert_response :redirect
    patch event_path(@event), params: { event: { destination: "Paris" } }
    assert_equal "London", @event.reload.destination
  end

  test "once the vote is launched, profiles are locked too" do
    @event.preferences.create!(user: @guest, notes: "long walks")
    @event.update_columns(vote_deadline: 12.hours.from_now)
    sign_in @guest
    get event_path(@event)
    assert_select ".person-row a", text: "Share my profile", count: 0
    assert_select ".person-row button", text: "Cancel", count: 0

    get edit_event_preference_path(@event)
    assert_response :redirect
    patch event_preference_path(@event), params: { preference: { notes: "museums" } }
    assert_equal "long walks", @event.preferences.find_by(user: @guest).notes
    delete event_preference_path(@event)
    assert @event.preferences.find_by(user: @guest).shared
  end
end
