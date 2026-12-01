require "test_helper"

class InvitationsFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(email: "org@test.io", password: "secret123")
    @guest = User.create!(email: "guest@test.io", password: "secret123")
    @event = @org.events.create!(title: "Trip", category: "trip", destination: "Lyon", time_from: 1.day.from_now)
  end

  test "organizer invites by email, cannot invite twice, can remind" do
    sign_in @org
    get event_path(@event)
    assert_select "input[type=email][name='invitation[email]']"

    post event_invitations_path(@event), params: { invitation: { email: " GUEST@test.io " } }
    assert_redirected_to event_path(@event)
    assert_equal "pending", @event.invitations.find_by(user: @guest).status

    post event_invitations_path(@event), params: { invitation: { email: "guest@test.io" } }
    follow_redirect!
    assert_match "already invited", response.body

    post event_invitations_path(@event), params: { invitation: { email: "nobody@test.io" } }
    follow_redirect!
    assert_match "No user found", response.body

    patch remind_invitation_path(@event.invitations.first)
    follow_redirect!
    assert_match "Reminder sent", response.body
  end

  test "invitee accepts, cannot invite or remind" do
    invitation = @event.invitations.create!(user: @guest)
    sign_in @guest

    get event_path(@event)
    assert_response :success
    assert_select "button", text: "Join the trip"
    assert_select "input[name='invitation[email]']", count: 0

    patch invitation_path(invitation), params: { invitation: { status: "accepted" } }
    assert_equal "accepted", invitation.reload.status

    patch remind_invitation_path(invitation)
    follow_redirect!
    assert_match "not authorized", response.body

    post event_invitations_path(@event), params: { invitation: { email: "org@test.io" } }
    follow_redirect!
    assert_match "not authorized", response.body
  end

  test "stranger cannot see the event or answer an invitation" do
    stranger = User.create!(email: "x@test.io", password: "secret123")
    invitation = @event.invitations.create!(user: @guest)
    sign_in stranger

    get event_path(@event)
    assert_redirected_to root_path
    patch invitation_path(invitation), params: { invitation: { status: "accepted" } }
    assert_equal "pending", invitation.reload.status
  end
end
