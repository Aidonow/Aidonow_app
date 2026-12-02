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

  test "guest has no pencil and cannot edit" do
    sign_in @guest
    get event_path(@event)
    assert_select "a.btn-icon", 0
    get edit_event_path(@event)
    assert_redirected_to root_path
    patch event_path(@event), params: { event: { destination: "Paris" } }
    assert_equal "London", @event.reload.destination
  end
end
