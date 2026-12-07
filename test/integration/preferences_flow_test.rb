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
    assert_select "[data-controller=like-chip]", 2 * Preference::FOOD_SHOWN + 2 # + the 2 "+" templates

    patch event_preference_path(@event), params: { preference: {
      interests: ["", "nature", "terrace", "hacking"],
      constraints: ["", "dog"],
      foods: { "korean" => "like", "italian" => "like", "british" => "", "pizza" => "like" },
      budgets: "$$", notes: "Long walks please", message: "Arriving Saturday 10:30"
    } }
    assert_redirected_to event_path(@event)

    pref = @event.preferences.find_by(user: @guest)
    assert_equal %w[nature terrace hacking], pref.interests # "hacking" = typed with the + button
    assert_equal %w[dog], pref.constraints
    assert_equal({ "korean" => "like", "italian" => "like", "pizza" => "like" }, pref.foods)
    assert_equal %w[korean italian pizza], pref.liked_foods
    assert_equal "accepted", @invitation.reload.status

    follow_redirect!
    assert_select ".person-message", /Arriving Saturday/
    assert_select "button", "Cancel"

    get edit_event_preference_path(@event)
    assert_select "h1.page-title", /My profile for London/
    assert_select "#interest_nature[checked]"
    assert_select ".food-section .chip-group input[name='preference[foods][korean]'][value=like]", 1,
                  "a liked food outside the first 5 stays visible"
    assert_select ".chip-pick[data-key=korean]", 0
    assert_select ".food-section .chip-group input[name='preference[foods][pizza]'][value=like]", 1, "typed food"
  end

  test "invalid budget re-renders the form" do
    sign_in @org
    patch event_preference_path(@event), params: { preference: { budgets: "$$$$" } }
    assert_response :unprocessable_entity
  end

  test "stranger cannot edit preferences" do
    sign_in User.create!(username: "X", email: "x@test.io", password: "secret123")
    get edit_event_preference_path(@event)
    assert_redirected_to root_path
  end

  test "food & drinks and activities: 3 chips shown, + for the rest or a typed one sent to the AI" do
    sign_in @guest
    get edit_event_preference_path(@event)
    shown = ->(field) { css_select(".chip-group > .chip-check input[name='preference[#{field}][]']").map { |i| i["value"] } }
    assert_equal %w[restaurant takeaway bar_pub], shown.(:eat_styles)
    assert_equal %w[museums nature shopping], shown.(:activity_styles)
    assert_select "[data-controller~=chip-picker]", 4 # 2 food sections + the 2 styles
    assert_select ".chip-pick[data-key=brunch]", 1 # the rest of the list is in "+"
    assert_select ".chip-pick[data-key=restaurant]", 0

    patch event_preference_path(@event), params: { preference: {
      eat_styles: ["", "bar_pub", "brunch", " Rooftop   bars "], activity_styles: ["", "museums"]
    } }
    pref = @event.preferences.find_by(user: @guest)
    assert_equal ["bar_pub", "brunch", "Rooftop bars"], pref.eat_styles
    assert_equal %w[museums], pref.activity_styles
    assert_match "Food & drinks: Bar / Pub, Brunch, Rooftop bars", pref.prompt_details.map { |k, v| "#{k}: #{v}" }.join("\n")
    assert_includes SuggestionsGenerator.new(@event, client: FakeOpenAIClient.new).prompt, "Rooftop bars (1) → places that fit \"Rooftop bars\""

    get edit_event_preference_path(@event) # a chosen style outside the 3 stays shown, the typed one too
    assert_equal ["restaurant", "takeaway", "bar_pub", "brunch", "Rooftop bars"], shown.(:eat_styles)
    assert_select ".chip-pick[data-key=brunch]", 0

    patch event_preference_path(@event), params: { preference: { eat_styles: [""] } } # all unchecked
    assert_equal [], pref.reload.eat_styles
  end

  test "only the styles of the kinds the organizer wants are shown" do
    @event.update!(kinds: %w[eat])
    sign_in @guest
    get edit_event_preference_path(@event)
    assert_select ".chip-group > .chip-check input[name='preference[eat_styles][]']", 3
    assert_select "input[name='preference[activity_styles][]']", 0
  end

  test "budget chips show their range, and + turns an exact budget into a selected chip" do
    @event.preferences.create!(user: @guest, budgets: "$$")
    sign_in @guest
    get edit_event_preference_path(@event)
    assert_select ".budget-range", "$20–40"
    assert_select "#budget_1[checked]"
    assert_select ".budget-options button.chip-add:not([hidden])", "+" # same "+" chip as Food and Interests
    assert_select "[data-budget-amount-target=exactChip][hidden]"
    assert_select "[data-budget-amount-target=currency] option[value=VND]", "VND" # code only

    # What the form sends once the amount is added: the exact radio (budgets "") + the hidden fields
    patch event_preference_path(@event), params: { preference: { budgets: "", budget_amount: "1500000000", budget_currency: "VND" } }
    pref = @event.preferences.find_by(user: @guest)
    assert_equal [nil, 1_500_000_000, "VND"], [pref.budgets, pref.budget_amount, pref.budget_currency]

    get edit_event_preference_path(@event)
    assert_select "[data-budget-amount-target=exactChip]:not([hidden]) #budget_exact[checked]"
    assert_select "label[for=budget_exact]", "1 500 000 000 VND"
    assert_select "#budget_1[checked]", 0
    assert_select ".budget-options button.chip-add[hidden]"

    # Picking a $ chip again empties the hidden amount
    patch event_preference_path(@event), params: { preference: { budgets: "$", budget_amount: "", budget_currency: "" } }
    assert_equal ["$", nil, nil], [pref.reload.budgets, pref.budget_amount, pref.budget_currency]
  end

  test "an exact budget replaces the $ chip, even if both are sent" do
    sign_in @guest
    patch event_preference_path(@event), params: { preference: { budgets: "$$", budget_amount: "1 500", budget_currency: "EUR" } }
    pref = @event.preferences.find_by(user: @guest)
    assert_equal [nil, 1500, "1 500 EUR"], [pref.budgets, pref.budget_amount, pref.exact_budget]
  end

  test "an exact budget must be a positive whole number in a known currency" do
    sign_in @guest
    patch event_preference_path(@event), params: { preference: { budget_amount: "-5", budget_currency: "EUR" } }
    assert_response :unprocessable_entity
    patch event_preference_path(@event), params: { preference: { budget_amount: "30", budget_currency: "XYZ" } }
    assert_response :unprocessable_entity
    patch event_preference_path(@event), params: { preference: { budget_amount: "12 345 678 901", budget_currency: "VND" } }
    assert_response :unprocessable_entity # more than 10 digits
  end

  test "cancel hides the profile but keeps its choices, sharing again brings them back" do
    @guest.preferences.create!(event: nil, interests: %w[culture]) # profile: must not overwrite the trip choices
    sign_in @guest
    patch event_preference_path(@event), params: { preference: {
      interests: ["", "nature"], eat_styles: ["", "bar_pub"], budgets: "", budget_amount: "1500", budget_currency: "EUR",
      notes: "Long walks", message: "Hi all"
    } }
    pref = @event.preferences.find_by(user: @guest)

    delete event_preference_path(@event)
    assert_redirected_to event_path(@event)
    assert_not pref.reload.shared
    assert_equal %w[nature], pref.interests, "the choices are kept"
    assert_not @event.shared_preferences.exists?(user: @guest)
    assert_equal 0, @event.profile_stats[:profiles]
    assert_not_includes SuggestionsGenerator.new(@event, client: FakeOpenAIClient.new(suggestions: [])).prompt, "Long walks"

    follow_redirect!
    assert_select ".person-message", 0
    assert_select "a", "Share my profile"

    get edit_event_preference_path(@event)
    assert_select ".caption", /Your choices from last time/
    assert_select "#interest_nature[checked]"
    assert_select "#interest_culture[checked]", 0
    assert_select "#eat_styles_bar_pub[checked]"
    assert_select "label[for=budget_exact]", "1 500 EUR"
    assert_select "textarea[name='preference[notes]']", "Long walks"

    patch event_preference_path(@event), params: { preference: { notes: "Long walks" } }
    assert pref.reload.shared
    assert_equal 1, @event.profile_stats[:profiles]
  end
end
