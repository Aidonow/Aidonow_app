require "test_helper"

class InvitationsFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Org", email: "org@test.io", password: "secret123")
    @guest = User.create!(username: "Guest", email: "guest@test.io", password: "secret123")
    @event = @org.events.create!(title: "Trip", category: "trip", destination: "Lyon", time_from: 1.day.from_now)
  end

  test "organizer invites by email, cannot invite twice, can remind" do
    sign_in @org
    get event_path(@event)
    assert_select "input[name='invitation[query]']"

    post event_invitations_path(@event), params: { invitation: { query: " GUEST@test.io " } }
    assert_redirected_to event_path(@event)
    assert_equal "pending", @event.invitations.find_by(user: @guest).status

    post event_invitations_path(@event), params: { invitation: { query: "guest@test.io" } }
    follow_redirect!
    assert_match "already invited", response.body

    post event_invitations_path(@event), params: { invitation: { query: "nobody@test.io" } }
    follow_redirect!
    assert_match "Nobody called", response.body

    patch remind_invitation_path(@event.invitations.first)
    follow_redirect!
    assert_match "Reminder sent", response.body
  end

  test "invitee accepts, cannot invite or remind" do
    invitation = @event.invitations.create!(user: @guest)
    sign_in @guest

    get event_path(@event)
    assert_response :success
    assert_select "a", text: "Join"
    assert_select "input[name='invitation[query]']", count: 0

    patch invitation_path(invitation), params: { invitation: { status: "accepted" } }
    assert_equal "accepted", invitation.reload.status

    patch remind_invitation_path(invitation)
    follow_redirect!
    assert_match "not authorized", response.body

    post event_invitations_path(@event), params: { invitation: { query: "org@test.io" } }
    follow_redirect!
    assert_match "not authorized", response.body
  end

  test "stranger cannot see the event or answer an invitation" do
    stranger = User.create!(username: "X", email: "x@test.io", password: "secret123")
    invitation = @event.invitations.create!(user: @guest)
    sign_in stranger

    get event_path(@event)
    assert_redirected_to root_path
    patch invitation_path(invitation), params: { invitation: { status: "accepted" } }
    assert_equal "pending", invitation.reload.status
  end

  test "declining takes you off the trip: home, no card, no trip page, no plan" do
    invitation = @event.invitations.create!(user: @guest)
    sign_in @guest
    get root_path
    assert_select ".trip-card", 1

    patch invitation_path(invitation), params: { invitation: { status: "declined" } }
    assert_redirected_to root_path
    assert_equal "Invitation declined.", flash[:notice]
    follow_redirect!
    assert_select ".trip-card", 0

    get event_path(@event)
    assert_redirected_to root_path
    @event.create_result!(content: "Day 1")
    get event_result_path(@event)
    assert_redirected_to root_path
    get event_suggestions_path(@event)
    assert_redirected_to root_path

    sign_in @org # the organizer still sees them, marked "Declined"
    get event_path(@event)
    assert_select ".person-status.status-no", "Declined"
  end
end
