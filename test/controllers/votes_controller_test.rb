require "test_helper"

class VotesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.update_columns(vote_deadline: 1.day.from_now, suggestions_status: "ready") # vote open
    @event.preferences.create!(user: @lea)
    @mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    sign_in @lea
  end

  test "from the deck (JSON): saves the stars and answers 204" do
    post suggestion_votes_path(@mezze), params: { rating: 4 }, as: :json

    assert_response :no_content
    assert_equal 4, @mezze.vote_by(@lea.reload).rating
  end

  test "rating again changes the stars" do
    @mezze.votes.create!(user: @lea, rating: 2)
    post suggestion_votes_path(@mezze), params: { rating: 5 }, as: :json

    assert_response :no_content
    assert_equal [5], @mezze.votes.pluck(:rating)
  end

  test "an invalid rating is refused" do
    post suggestion_votes_path(@mezze), params: { rating: 9 }, as: :json

    assert_response :unprocessable_entity
    assert_empty @mezze.votes
  end

  test "without JavaScript: back to the deck" do
    post suggestion_votes_path(@mezze), params: { rating: 3 }

    assert_redirected_to event_suggestions_path(@event)
    assert_equal 3, @mezze.votes.first.rating
  end

  test "after submitting the votes, the stars can't change" do
    @event.preferences.find_by(user: @lea).update!(voted_at: Time.current)
    post suggestion_votes_path(@mezze), params: { rating: 4 }, as: :json

    assert_response :redirect # refused by the policy (ApplicationController#user_not_authorized)
    assert_empty @mezze.votes
  end
end
