require "test_helper"

class UsernameTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "sign up asks for a name, and it is shown instead of the email" do
    get new_user_registration_path
    assert_select "input[name='user[username]'][required]"

    post user_registration_path, params: { user: { username: "", email: "zoe@test.io",
                                                   password: "secret123", password_confirmation: "secret123" } }
    assert_not User.exists?(email: "zoe@test.io")

    post user_registration_path, params: { user: { username: "Zoé", email: "zoe@test.io",
                                                   password: "secret123", password_confirmation: "secret123" } }
    zoe = User.find_by!(email: "zoe@test.io")
    assert_equal "Zoé", zoe.username

    event = zoe.events.create!(destination: "Rome", category: "trip", time_from: 2.days.from_now)
    get event_path(event)
    assert_select ".person-name", "Zoé (you)"
  end

  test "invite search finds a companion by name or by email" do
    org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    friend = User.create!(username: "Karim", email: "kb1990@test.io", password: "secret123")
    past = org.events.create!(destination: "Paris", category: "trip", time_from: 1.month.ago)
    past.invitations.create!(user: friend, status: "accepted")
    trip = org.events.create!(destination: "Rome", category: "trip", time_from: 1.month.from_now)
    sign_in org

    get suggestions_event_invitations_path(trip, q: "kar")
    assert_equal ["Karim"], response.parsed_body.map { |u| u["name"] }
    get suggestions_event_invitations_path(trip, q: "kb19")
    assert_equal ["Karim"], response.parsed_body.map { |u| u["name"] }

    post event_invitations_path(trip), params: { invitation: { query: "karim" } }
    assert trip.invitations.exists?(user: friend)
  end
end
