require "test_helper"

class InviteByNameAndRemoveTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @karim = User.create!(username: "Karim", email: "karim@test.io", password: "secret123")
    @kate = User.create!(username: "Kate", email: "kate@test.io", password: "secret123")
    @hugo = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @hugo, status: "accepted")

    # Lea already traveled with Karim and Kate (both joined a past trip), not with Zack
    @zack = User.create!(username: "Zack", email: "zack@test.io", password: "secret123")
    past = @org.events.create!(destination: "Rome", category: "trip", time_from: 30.days.ago)
    [@karim, @kate].each { |u| past.invitations.create!(user: u, status: "accepted") }
    past.invitations.create!(user: @zack, status: "declined")
  end

  test "suggestions match names, skip people already on the trip" do
    sign_in @org
    get suggestions_event_invitations_path(@event, q: "K")
    assert_equal %w[Karim Kate], response.parsed_body.map { |u| u["name"] }
    assert_not response.body.include?("@"), "emails are never sent to the browser"

    get suggestions_event_invitations_path(@event, q: "hu")
    assert_empty response.parsed_body, "Hugo is already invited"
    get suggestions_event_invitations_path(@event, q: "le")
    assert_empty response.parsed_body, "the organizer is not suggested"
    get suggestions_event_invitations_path(@event, q: "100%")
    assert_empty response.parsed_body
    get suggestions_event_invitations_path(@event, q: "z")
    assert_empty response.parsed_body, "Zack never traveled with Lea"
  end

  test "only travel companions by name or pick; anyone by full email" do
    sign_in @org
    post event_invitations_path(@event), params: { invitation: { query: "zack" } }
    follow_redirect!
    assert_match "isn&#39;t someone you&#39;ve traveled with", response.body
    post event_invitations_path(@event), params: { invitation: { query: "z", user_id: @zack.id } }
    assert_not @event.invitations.exists?(user: @zack)

    post event_invitations_path(@event), params: { invitation: { query: "zack@test.io" } }
    assert @event.invitations.exists?(user: @zack)
  end

  test "guests cannot use the suggestions" do
    sign_in @hugo
    get suggestions_event_invitations_path(@event, q: "k")
    assert_redirected_to root_path
  end

  test "invite by typed name, by picked suggestion, unknown name" do
    sign_in @org
    post event_invitations_path(@event), params: { invitation: { query: "Karim" } }
    follow_redirect!
    assert_match "Karim has been invited", response.body
    assert @event.invitations.exists?(user: @karim)

    post event_invitations_path(@event), params: { invitation: { query: "Ka", user_id: @kate.id } }
    assert @event.invitations.exists?(user: @kate)

    post event_invitations_path(@event), params: { invitation: { query: "Zoe" } }
    follow_redirect!
    assert_match "“Zoe” isn&#39;t someone you&#39;ve traveled with", response.body
  end

  test "organizer removes a guest, with their profile" do
    invitation = @event.invitations.find_by(user: @hugo)
    @event.preferences.create!(user: @hugo, notes: "No sushi")

    sign_in @org
    get event_path(@event)
    assert_select "form[action=?] button[aria-label=?] i.fa-user-minus", invitation_path(invitation), "Remove Hugo from the trip"

    delete invitation_path(invitation)
    assert_redirected_to event_path(@event)
    assert_not @event.invitations.exists?(user: @hugo)
    assert_not @event.preferences.exists?(user: @hugo)

    sign_in @hugo
    get event_path(@event)
    assert_redirected_to root_path, "a removed guest loses access"
  end

  test "a guest cannot remove anyone" do
    other = @event.invitations.create!(user: @karim)
    sign_in @hugo
    get event_path(@event)
    assert_select "button[aria-label^='Remove']", 0
    delete invitation_path(other)
    assert @event.invitations.exists?(user: @karim)
  end
end
