require "test_helper"

class InviteLinkTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @friend = User.create!(username: "Karim", email: "karim@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @link = join_path(@event.join_token)
  end

  test "organizer sees the link with a copy button, guests don't" do
    sign_in @org
    get event_path(@event)
    assert_select "[data-controller=clipboard] input[value=?]", join_url(@event.invitation_link)
    assert_select "button", "Copy link"

    @event.invitations.create!(user: @friend, status: "accepted")
    sign_in @friend
    get event_path(@event)
    assert_select "[data-controller=clipboard]", 0
  end

  test "logged-out friend logs in and lands on the share-profile page" do
    get @link
    assert_redirected_to new_user_session_path

    post user_session_path, params: { user: { email: @friend.email, password: "secret123" } }
    assert_redirected_to @link
    follow_redirect!
    assert_redirected_to edit_event_preference_path(@event)
    assert_equal "pending", @event.invitations.find_by(user: @friend).status

    follow_redirect!
    assert_select ".invite-banner h1", /Lea invited you to London/
  end

  test "opening the link twice does not duplicate, a declined friend can rejoin" do
    sign_in @friend
    2.times { get @link }
    assert_equal 1, @event.invitations.where(user: @friend).count

    @event.invitations.find_by(user: @friend).update!(status: "declined")
    get @link
    assert_equal "pending", @event.invitations.find_by(user: @friend).status
  end

  test "organizer opening own link goes to the trip, bad token is a 404" do
    sign_in @org
    get @link
    assert_redirected_to event_path(@event)
    assert_equal 0, @event.invitations.count

    get join_path("nope")
    assert_response :not_found
  end

  test "once the vote is launched, the link no longer accepts new members" do
    @event.update_columns(vote_deadline: 12.hours.from_now)
    sign_in @friend
    get @link
    assert_redirected_to root_path
    assert_match(/no longer accepts new members/, flash[:alert])
    assert_not @event.invitations.exists?(user: @friend)
  end

  test "once the vote is launched, someone already on the trip lands on the trip page" do
    @event.invitations.create!(user: @friend, status: "accepted")
    @event.update_columns(vote_deadline: 12.hours.from_now)
    sign_in @friend
    get @link
    assert_redirected_to event_path(@event)
  end

  test "the invite form keeps what you type on a live refresh, but isn't permanent (so a refresh can remove it)" do
    sign_in @org
    get event_path(@event)
    assert_select "#invite_friend_form:not([data-turbo-permanent])[data-action*='turbo:before-morph-element->friend-search#keepWhileTyping']"
  end

  test "once the vote is launched, the organizer can no longer invite" do
    @event.update_columns(vote_deadline: 12.hours.from_now)
    sign_in @org
    get event_path(@event)
    assert_select "[data-controller=clipboard]", 0
    assert_select "#invite_friend_form", 0
    assert_select "p.caption", /Invitations are closed once the vote is launched/

    @org.events.create!(destination: "Paris", category: "trip", time_from: 1.day.ago)
         .invitations.create!(user: @friend, status: "accepted") # a travel companion
    assert_no_difference "Invitation.count" do
      post event_invitations_path(@event), params: { invitation: { user_id: @friend.id, query: "Karim" } }
    end
  end
end
