require "test_helper"

class TripPagesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(email: "lea@test.io", password: "secret123")
    @guest = User.create!(email: "hugo@test.io", password: "secret123")
    @upcoming = @org.events.create!(destination: "London", category: "trip",
                                    time_from: 3.days.from_now.change(hour: 10), time_to: 4.days.from_now.change(hour: 18))
    @past = @org.events.create!(destination: "Lisbon", category: "trip",
                                time_from: 30.days.ago, time_to: 29.days.ago)
    @upcoming.invitations.create!(user: @guest)
  end

  test "home renders signed out and in" do
    get root_path
    assert_select "h1", /the group decides/
    sign_in @org
    get root_path
    assert_select "a", "My trips"
  end

  test "my trips splits upcoming and past, title defaults to destination" do
    sign_in @org
    get events_path
    assert_response :success
    assert_select ".card-hero .card-hero-title", "London"
    assert_select ".card-ad .card-title-sm", "Lisbon"
    assert_select ".card-hero .avatar-stack .avatar-initial", 2
    assert_select ".section-title", "Past trips"
  end

  test "invitee sees the trip with a new-invite chip and the invite banner" do
    sign_in @guest
    get events_path
    assert_select ".chip-coral", "New invite"
    get event_path(@upcoming)
    assert_select ".invite-banner h1", /Lea invited you to London/
  end

  test "new trip form renders and creates" do
    sign_in @org
    get new_event_path
    assert_response :success
    assert_select "[data-controller=trip-duration]"
    post events_path, params: { event: { destination: "Paris", category: "outing", time_from: 2.days.from_now } }
    assert_equal "Paris", Event.last.title
    follow_redirect!
    assert_select ".section-title", "Who's coming?"
  end
end
