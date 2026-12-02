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

  test "the name can be changed from My profile, without a password" do
    lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    sign_in lea
    get profile_path
    assert_select "input[name='username'][value='Lea']"

    patch profile_path, params: { username: "Léa D.", preference: { budgets: "$$" } }
    assert_redirected_to root_path
    assert_equal "Léa D.", lea.reload.username

    patch profile_path, params: { username: "", preference: { budgets: "$" } }
    assert_response :unprocessable_entity
    assert_equal "Léa D.", lea.reload.username
    assert_equal "$$", lea.profile.budgets, "nothing is saved when the name is invalid"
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
