require "test_helper"

class ProfileTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @hugo = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @hugo.events.create!(destination: "London", category: "trip",
                                  time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @lea)
  end

  test "profile page renders the three sections and is linked from the navbar" do
    sign_in @lea
    get profile_path
    assert_response :success
    assert_select "h1", "My profile"
    assert_equal ["Name", "Profile picture", "Food", "Interests", "Budget", "My constraints"], css_select(".field-title").map(&:text)
    assert_select ".dropdown-menu a[href=?]", profile_path
  end

  test "saving the profile stores a preference without event" do
    sign_in @lea
    patch profile_path, params: { preference: {
      constraints: ["", "kids"], budgets: "$$", interests: ["", "nature"],
      foods: { "japanese" => "like", "korean" => "avoid" }
    } }
    assert_redirected_to root_path

    profile = @lea.reload.profile
    assert profile.profile?
    assert_equal %w[kids], profile.constraints
    assert_equal({ "japanese" => "like", "korean" => "avoid" }, profile.foods)
    assert_equal 0, @event.preferences.count, "the profile is not a trip preference"

    get profile_path
    assert_select "#constraint_kids[checked]"
    assert_select "#budget_1[checked]"
  end

  test "the profile's exact budget is saved and copied into a new trip preference" do
    sign_in @lea
    patch profile_path, params: { preference: { budgets: "", budget_amount: "35", budget_currency: "EUR" } }
    assert_redirected_to root_path
    assert_equal "35 EUR", @lea.reload.profile.exact_budget

    get edit_event_preference_path(@event)
    assert_select "#budget_exact[checked]"
    assert_select "label[for=budget_exact]", "35 EUR"
    assert_select "input[type=hidden][name='preference[budget_currency]'][value=EUR]"
  end

  test "trip preferences show the same sections in the same order" do
    sign_in @lea
    get edit_event_preference_path(@event)
    titles = css_select(".field-title").map { |n| n.text.squish }
    assert_equal ["Food", "Interests", "Budget", "Extra details for this trip"], titles.first(4)
  end

  test "choosing an avatar shows it on the profile and in the navbar" do
    sign_in @lea
    get profile_path
    assert_select "input[name=avatar]", User::AVATARS.size + 1
    assert_select "#avatar_none[checked]"

    patch profile_path, params: { avatar: "surfeur", preference: { budgets: "$$" } }
    assert_redirected_to root_path
    assert_equal "surfeur", @lea.reload.avatar

    get profile_path
    assert_select "#avatar_surfeur[checked]"
    assert_select "#navbarDropdown img.avatar-img[src*=?]", "avatar-surfeur"

    patch profile_path, params: { avatar: "", preference: { budgets: "$$" } }
    assert_nil @lea.reload.avatar, "back to the initial"
  end

  test "an unknown avatar is refused" do
    sign_in @lea
    patch profile_path, params: { avatar: "../secret", preference: { budgets: "$$" } }
    assert_response :unprocessable_entity
    assert_nil @lea.reload.avatar
  end

  test "invalid budget re-renders" do
    sign_in @lea
    patch profile_path, params: { preference: { budgets: "$$$$" } }
    assert_response :unprocessable_entity
  end

  test "a new trip preference is pre-filled from the profile, then independent" do
    @lea.preferences.create!(event: nil, constraints: %w[dog], budgets: "$", interests: %w[culture])
    sign_in @lea

    get edit_event_preference_path(@event)
    assert_select "#constraint_dog[checked]"
    assert_select "#interest_culture[checked]"
    assert_select "a[href=?]", profile_path, text: "your profile"

    patch event_preference_path(@event), params: { preference: { constraints: [""], budgets: "$$$" } }
    assert_equal [], @event.preferences.find_by(user: @lea).constraints
    assert_equal %w[dog], @lea.reload.profile.constraints, "editing the trip doesn't touch the profile"
  end
end
