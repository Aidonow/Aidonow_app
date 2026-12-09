require "test_helper"

class DestinationsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "a signed-in user gets destination suggestions as JSON" do
    sign_in User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    get destinations_path(q: "lon")
    assert_response :success
    assert_equal [{ "name" => "London", "context" => "UK", "value" => "London, UK" }], response.parsed_body
  end

  test "signed out: no suggestions" do
    get destinations_path(q: "lon")
    assert_redirected_to new_user_session_path
  end

  test "the trip form asks our server, not an outside service" do
    sign_in User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    get new_event_path
    assert_select "[data-controller='place-search'][data-place-search-url-value=?]", destinations_path
  end
end
