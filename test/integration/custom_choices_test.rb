require "test_helper"

class CustomChoicesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    sign_in @lea
  end

  test "each section has a + button and a chip template" do
    get profile_path
    assert_select "[data-controller~=chip-adder]", 2 # interests, constraints
    assert_select "[data-controller~=chip-picker]", 2 # type of food, cuisines of the world
    assert_select "button.chip-add", 5 # + the budget's exact amount
    assert_select "template[data-chip-adder-target=template]", 2
    assert_select "template[data-chip-picker-target=template]", 2
  end

  test "food shows the types first, then cuisines of the world" do
    get profile_path
    assert_equal ["Type of food", "Cuisines of the world"], css_select("p.caption").map(&:text).grep(/food|world/i)
    shown = ->(i) { css_select(".food-section")[i].css(".chip-group .chip-option").map { |c| c.text.squish } }
    assert_equal ["🍔 Fast food", "🌱 Vegetarian", "🍲 Traditional", "🕌 Halal", "🦞 Seafood"], shown.(0)
    assert_equal ["📍 Local cuisine", "🍝 Italian", "🥐 French", "🍣 Japanese", "🌮 Mexican"], shown.(1)
    more = ->(i) { css_select(".food-section")[i].css(".food-panel[hidden] .chip-pick").map { |c| c["data-name"] } }
    assert_equal %w[Vegan Pizzeria Kebab Tapas BBQ Steakhouse Street\ food], more.(0)
    assert_includes more.(1), "Indian"
    assert_includes more.(1), "Chinese"
    assert_select ".food-panel input[placeholder='Other…']", 2
  end

  test "custom values are saved, shown again and sent to the AI" do
    patch profile_path, params: { preference: {
      interests: ["", "nature", "  Rock   climbing "],
      constraints: ["", "kids", "Nut allergy"],
      foods: { "italian" => "like", "Thai" => "like", "  Spicy   food " => "like", "Ramen" => "", "korean" => "avoid" }
    } }
    assert_redirected_to root_path

    profile = @lea.reload.profile
    assert_equal ["nature", "Rock climbing"], profile.interests
    assert_equal ["kids", "Nut allergy"], profile.constraints
    assert_equal({ "italian" => "like", "Thai" => "like", "Spicy food" => "like" }, profile.foods, "no more \"avoid\"")

    details = profile.prompt_details
    assert_equal "Italian, Thai, Spicy food", details["Likes"]
    assert_nil details["Avoids"]
    assert_equal "With children, Nut allergy", details["Constraints"]

    get profile_path
    assert_select "label", "Rock climbing"
    assert_select "input[type=checkbox][value='Nut allergy'][checked]"
    assert_select "input[name='preference[foods][Thai]'][value=like]"
  end

  test "custom values are limited in number and length" do
    many = (1..8).map { |i| "Hobby #{i}" }
    patch profile_path, params: { preference: { interests: many + ["x" * 80] } }
    interests = @lea.reload.profile.interests
    assert_equal Preference::CUSTOM_MAX, interests.size
    assert interests.all? { |v| v.length <= Preference::CUSTOM_LENGTH }
  end

  test "long press: every chip can be removed, the foods of the list go back to +" do
    @lea.preferences.create!(event: nil, foods: { "italian" => "like", "korean" => "like", "Ramen" => "like" },
                             interests: %w[nature Karaoke], constraints: %w[kids Nut\ allergy])
    get profile_path

    assert_select "[data-controller~=chip-jiggle]", 4 # 2 food sections, interests, constraints
    assert_select ".food-section > .chip-group > :not([data-removable]):not(.chip-add)", 0
    assert_select ".food-section .chip-group > [data-key=fastfood][data-removable]"
    assert_select ".food-section .chip-group > [data-key=korean][data-removable]"
    assert_select ".chip-group > .chip-check[data-removable]", Preference::INTERESTS.size + Preference::CONSTRAINTS.size + 2
    assert_select ".chip-group > .chip-check[data-custom]", 2 # Karaoke, Nut allergy
    assert_select ".food-section[data-action*='chip-jiggle:removed->chip-picker#restore']", 2
    assert_select "[data-action*='chip-jiggle:removed->chip-adder#stash']", 2
  end

  test "a removed food is not saved any more" do
    patch profile_path, params: { preference: { foods: { "italian" => "like", "korean" => "like" } } }
    patch profile_path, params: { preference: { foods: { "italian" => "like" } } } # korean's chip was removed
    assert_equal({ "italian" => "like" }, @lea.reload.profile.foods)
  end

  test "budget: same width for $ $$ $$$, the + on their line" do
    get profile_path
    assert_select ".pref-form .budget-option .chip-option", 3
    assert_select ".pref-form .budget-options > .chip-add", 1
  end
end
