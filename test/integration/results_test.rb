require "test_helper"

class ResultsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @outsider = User.create!(username: "Max", email: "max@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip", time_from: 3.days.from_now)
  end

  test "a participant sees the result page" do
    sign_in @org
    get event_result_path(@event)
    assert_response :success
  end

  test "an outsider cannot see the result page" do
    sign_in @outsider
    get event_result_path(@event)
    assert_redirected_to root_path
  end
end
