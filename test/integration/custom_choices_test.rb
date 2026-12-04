require "test_helper"

class CustomChoicesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    sign_in @lea
  end

  test "each section has a + button and a chip template" do
    get profile_path
    assert_select "[data-controller=chip-adder]", 3
    assert_select "button.chip-add", 4 # + the budget's exact amount
    assert_select "template[data-chip-adder-target=template]", 3
  end

  test "food shows the types first, then cuisines of the world" do
    get profile_path
    assert_equal ["Type of food", "Cuisines of the world"], css_select("p.caption").map(&:text).grep(/food|world/i)
    groups = css_select("[data-controller=chip-adder] .chip-group")
    assert_match "Fast food", groups[0].text
    assert_match "Steakhouse", groups[0].text
    assert_match "Japanese", groups[1].text
    assert_no_match "Japanese", groups[0].text
  end

  test "custom values are saved, shown again and sent to the AI" do
    patch profile_path, params: { preference: {
      interests: ["", "nature", "  Rock   climbing "],
      constraints: ["", "kids", "Nut allergy"],
      foods: { "italian" => "like", "Thai" => "like", "  Spicy   food " => "avoid", "Ramen" => "" }
    } }
    assert_redirected_to root_path

    profile = @lea.reload.profile
    assert_equal ["nature", "Rock climbing"], profile.interests
    assert_equal ["kids", "Nut allergy"], profile.constraints
    assert_equal({ "italian" => "like", "Thai" => "like", "Spicy food" => "avoid" }, profile.foods)

    details = profile.prompt_details
    assert_equal "Italian, Thai", details["Likes"]
    assert_equal "Spicy food", details["Avoids"]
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
end
