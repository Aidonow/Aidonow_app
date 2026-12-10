require "test_helper"

class TripPagesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @upcoming = @org.events.create!(destination: "London", category: "trip",
                                    time_from: 3.days.from_now.change(hour: 10), time_to: 4.days.from_now.change(hour: 18))
    @past = @org.events.create!(destination: "Lisbon", category: "trip",
                                time_from: 30.days.ago, time_to: 29.days.ago)
    @upcoming.invitations.create!(user: @guest)
  end

  test "home signed out shows sign up, no trips" do
    get root_path
    assert_select "h1.page-title.mb-4", /Less debating\. More departing\./
    assert_select ".action-bar .btn-chatbot", 0
    assert_select "a", "Sign up"
    assert_select ".card-ad", 0
    assert_select "a.home-me", 0
    assert_select "nav a.brand-logo img.brand-mark[src*=aidonow-mark]"
  end

  test "home lists upcoming trips and history, with a new trip button" do
    sign_in @org
    get root_path
    assert_response :success
    assert_select "a.home-me[href=?]", profile_path do
      assert_select ".avatar-xl[title=Lea]"
      assert_select ".home-me-name", "Lea"
      assert_select ".caption", "My profile"
    end
    assert_select ".section-title", "Coming up"
    assert_select ".card-ad .card-title-sm", "London"
    assert_select ".card-ad .card-title-sm", "Lisbon"
    assert_select ".avatar-stack .avatar-initial", 3 # London: Lea + Hugo, Lisbon: Lea
    assert_select ".card-ad .card-organizer", 2 do
      assert_select ".avatar-initial[title=Lea]"
    end
    assert_select ".card-ad .card-dates", /→/ # trip dates on every card
    assert_select ".card-ad .card-dates", text: / am| pm/, count: 0 # no hours
    assert_select ".card-ad .card-dates", /2 days, 1 night/ # dates and duration on one line
    assert_select ".trip-card.card-tone-#{@upcoming.id % ApplicationHelper::AVATAR_COLORS}:not(.trip-card-past)", 1
    assert_select ".trip-card.trip-card-past .card-title-sm", "Lisbon"
    assert_select ".trip-card-footer .caption", "2 people"
    assert_select ".trip-card-footer .trip-status-profiles", text: "Sharing profile", count: 2
    assert_select "turbo-cable-stream-source", 3 # each card follows its trip live, + the member's notifications
    assert_select ".section-title", "My history"
    assert_select "a[href=?]", new_event_path
    assert_select ".action-bar .justify-content-center a[href=?]", new_event_path, text: "+ New event"
  end

  test "home card status: the event tracker's step text" do
    sign_in @org
    status = -> { get root_path; css_select(".trip-card").first.at_css(".trip-status").text.strip }

    @upcoming.preferences.create!(user: @org)
    @upcoming.preferences.create!(user: @guest)
    assert_equal "All profiles shared", status.()
    @upcoming.update_columns(vote_deadline: 1.day.from_now, suggestions_status: "generating", suggestions_started_at: Time.current)
    assert_equal "AI finding", status.()
    @upcoming.update_columns(suggestions_status: "ready")
    @upcoming.suggestions.create!(name: "Mezze Lane", kind: "eat")
    assert_equal "Voting", status.()
    @upcoming.update_columns(vote_deadline: 1.hour.ago)
    assert_equal "Preparing plan", status.()
    @upcoming.create_result!(content: "Day 1")
    assert_equal "Plan decided", status.()
    assert_select ".trip-card .trip-status-done", 1
  end

  test "home cards: last updated first" do
    rome = @org.events.create!(destination: "Rome", category: "trip", time_from: 10.days.from_now)
    @upcoming.touch(time: 1.hour.from_now)
    rome.update_columns(updated_at: 1.day.ago)
    sign_in @org
    get root_path
    titles = css_select(".trip-card .card-title-sm").map { |t| t.text.strip }
    assert_equal %w[London Rome Lisbon], titles.map { |t| t.split.first }
  end

  test "a trip happening now is on top, out of Coming up, with the Now badge" do
    rome = @org.events.create!(destination: "Rome", category: "trip", time_from: 10.days.from_now)
    rome.update_columns(time_from: 2.hours.ago, time_to: 2.days.from_now, updated_at: 1.day.ago)
    @upcoming.touch(time: 1.hour.from_now)
    sign_in @org
    get root_path
    titles = css_select(".trip-card .card-title-sm").map { |t| t.text.split.first }
    assert_equal %w[Rome London Lisbon], titles
    # Rome comes before the "Coming up" title, London after it
    page = response.body
    assert page.index("Rome") < page.index("Coming up")
    assert page.index("Coming up") < page.index("London")
    assert_select ".trip-card .chip-now", 1
    assert_equal "Now", css_select(".trip-card").first.at_css(".chip-now").text.strip
    assert_equal "Happening now", css_select(".trip-card").first.at_css(".trip-status-now").text.strip
    assert_select ".trip-status-now", 1
  end

  test "a pending invite gets the coral card" do
    sign_in @guest
    get root_path
    assert_select ".trip-card.trip-card-invite .chip-coral", "New invite"
  end

  test "events index route is gone" do
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("/events", method: :get)
    end
  end

  test "invitee sees the trip with a new-invite chip and the invite banner" do
    sign_in @guest
    get root_path
    assert_select ".chip-coral", "New invite"
    get event_path(@upcoming)
    assert_select ".invite-banner h1", /Lea invited you to London/
  end

  test "new trip form renders and creates" do
    sign_in @org
    get new_event_path
    assert_response :success
    assert_select "[data-controller=trip-duration]"
    assert_select "input[type=checkbox][name='event[kinds][]'][value=eat][checked]"
    assert_select "input[type=checkbox][name='event[kinds][]'][value=activity][checked]"
    post events_path, params: { event: { destination: "Paris", category: "hangout", time_from: 2.days.from_now,
                                         kinds: ["", "eat"] } }
    assert_equal "Paris", Event.order(:id).last.title
    assert_equal %w[eat], Event.order(:id).last.kinds
    follow_redirect!
    assert_select ".section-title", "Group members"
  end
end
