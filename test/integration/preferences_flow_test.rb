require "test_helper"

class PreferencesFlowTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Awa", email: "awa@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @invitation = @event.invitations.create!(user: @guest)
  end

  test "invitee sees the invite header, shares profile and joins the trip" do
    sign_in @guest
    get edit_event_preference_path(@event)
    assert_response :success
    assert_select ".invite-banner h1", /Lea invited you to London/
    assert_select "[data-controller=tri-chip]", Preference::FOODS.size + 1 # + the "+" template

    patch event_preference_path(@event), params: { preference: {
      interests: ["", "nature", "terrace", "hacking"],
      constraints: ["", "dog"],
      foods: { "japanese" => "avoid", "italian" => "like", "british" => "", "pizza" => "like" },
      budgets: "€€", notes: "Long walks please", message: "Arriving Saturday 10:30"
    } }
    assert_redirected_to event_path(@event)

    pref = @event.preferences.find_by(user: @guest)
    assert_equal %w[nature terrace hacking], pref.interests # "hacking" = typed with the + button
    assert_equal %w[dog], pref.constraints
    assert_equal({ "japanese" => "avoid", "italian" => "like", "pizza" => "like" }, pref.foods)
    assert_equal %w[italian pizza], pref.liked_foods
    assert_equal "accepted", @invitation.reload.status

    follow_redirect!
    assert_select ".person-message", /Arriving Saturday/
    assert_select "button", "Cancel"

    get edit_event_preference_path(@event)
    assert_select "h1.page-title", /My profile for London/
    assert_select "#interest_nature[checked]"
    assert_select "input[name='preference[foods][japanese]'][value=avoid]"
  end

  test "invalid budget re-renders the form" do
    sign_in @org
    patch event_preference_path(@event), params: { preference: { budgets: "€€€€" } }
    assert_response :unprocessable_entity
  end

  test "stranger cannot edit preferences" do
    sign_in User.create!(username: "X", email: "x@test.io", password: "secret123")
    get edit_event_preference_path(@event)
    assert_redirected_to root_path
  end
end
