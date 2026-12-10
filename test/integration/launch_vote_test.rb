require "test_helper"

class LaunchVoteTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
    @event.invitations.create!(user: @guest)
    @event.preferences.create!(user: @org)
  end

  test "no launch button until the last member shares their profile" do
    sign_in @org
    get event_path(@event)
    assert_select "input[value='Launch the vote']", 0
    assert_match "once everyone has shared", response.body

    @event.preferences.create!(user: @guest)
    get event_path(@event)
    assert_select "input[value='Launch the vote']", 1
    assert_select "input[name='hours'][value='24']"
  end

  test "who's coming shows who has shared their profile" do
    sign_in @org
    get event_path(@event)
    assert_select ".person-status .status-ok", "Shared" # organizer
    assert_select "div.person-status", "Waiting"

    @event.preferences.create!(user: @guest)
    get event_path(@event)
    assert_select "div.person-status.status-ok", "Shared"
  end

  test "the vote tracker comes right after the trip title, no Profiles section" do
    sign_in @org
    get event_path(@event)
    body = response.body
    assert body.index("vote-tracker") < body.index("Group members")
    assert_no_match "profiles shared", body
  end

  test "you share or withdraw your profile from your own row" do
    sign_in @guest
    get event_path(@event)
    assert_select ".person-row a", "Share my profile"

    @event.preferences.create!(user: @guest)
    get event_path(@event)
    assert_select ".person-row button", "Cancel"
  end

  test "profile can no longer be withdrawn once the vote is launched" do
    pref = @event.preferences.create!(user: @guest)
    @event.update!(vote_deadline: 12.hours.from_now)
    sign_in @guest
    get event_path(@event)
    assert_select ".person-row button", { text: "Cancel", count: 0 }

    delete event_preference_path(@event)
    assert pref.reload.shared, "still shared: the vote is launched"
  end

  test "the vote page button only appears once the AI has finished" do
    @event.update_columns(suggestions_status: "generating", suggestions_started_at: Time.current, vote_deadline: 12.hours.from_now)
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    sign_in @org
    get event_path(@event)
    assert_match "preparing the suggestions", response.body
    assert_select "a[href='#{event_suggestions_path(@event)}']", 0

    @event.update_column(:suggestions_status, "ready")
    get event_path(@event)
    assert_select "a[href='#{event_suggestions_path(@event)}']", "Vote now"
  end

  test "while the AI works, one line types what it does, with totals only" do
    @event.preferences.find_by(user: @org).update!(foods: { "lebanese" => "like", "japanese" => "like" },
                                                   interests: %w[culture], budgets: "$", notes: "no spicy food")
    @event.preferences.create!(user: @guest, interests: %w[nature], notes: "long walks")
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "generating", suggestions_started_at: Time.current)
    sign_in @guest
    get event_path(@event)

    phrases = JSON.parse(css_select(".ai-typing").first["data-typewriter-phrases-value"])
    assert_equal ["Reading 2 food choices", "Reading 2 interests", "Matching 1 budget",
                  "Reading 2 private notes for the AI", "Looking for restaurants in London",
                  "Looking for activities in London", "Keeping places close to each other",
                  "Writing why each place fits the group", "Finishing…"], phrases # no "0 constraints"

    # Nobody sees what the others put in their profile. The falling background is the app's whole
    # catalog (a choice nobody made is there too), and it is the only place a preference's name shows.
    matrix = css_select(".ai-matrix span").map { |s| s.text.strip }
    assert_includes matrix, Preference::FOODS["steakhouse"]
    assert_equal Preference::FOODS.size + Preference::INTERESTS.size, (matrix & (Preference::FOODS.values + Preference::INTERESTS.values)).uniq.size
    outside = response.body.sub(%r{<div class="ai-matrix".*?\n</div>}m, "")
    assert_no_match(/no spicy food|long walks|Lebanese|Japanese|Culture|Nature/, outside)
  end

  test "submit my votes: only once everything is rated, then locked, then Voted status" do
    @event.preferences.create!(user: @guest)
    eat = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    visit = @event.suggestions.create!(name: "Tate Modern", kind: "activity")
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    sign_in @guest

    get event_suggestions_path(@event, view: "recap")
    assert_select ".flash-recap-actions a", "Rate the rest (0/2)"
    assert_select ".flash-recap-actions button", 0

    post suggestion_votes_path(eat), params: { rating: 4 }
    follow_redirect! # next card, counter updated
    assert_select ".deck-progress", /1\s*\/ 2 rated/

    patch submit_votes_event_path(@event) # not everything rated yet
    assert_not @event.voted?(@guest)

    post suggestion_votes_path(visit), params: { rating: 2 }
    get event_suggestions_path(@event)
    assert_select ".flash-recap-actions button", "Submit my votes"

    patch submit_votes_event_path(@event)
    assert_redirected_to event_path(@event)
    assert @event.voted?(@guest)

    # Locked: stars can't change any more
    post suggestion_votes_path(eat), params: { rating: 1 }
    assert_equal 4, eat.votes.find_by(user: @guest).rating
    get event_suggestions_path(@event)
    assert_select ".star-btn", 0 # read-only recap, even with ?start=
    assert_select ".flash-recap div.flash-recap-row", 2
    get event_suggestions_path(@event, start: eat.id)
    assert_select ".star-btn", 0
    assert_select ".flash-recap-actions a", /Your votes are in/

    get event_path(@event)
    assert_select "div.person-status.status-ok", "Voted"
    assert_match "1 of 2", response.body
    assert @event.reload.vote_open? # organizer hasn't voted yet
  end

  test "the last member to vote closes the vote" do
    @event.preferences.create!(user: @guest)
    eat = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    @event.preferences.find_by(user: @guest).update!(voted_at: 1.minute.ago)

    sign_in @org
    post suggestion_votes_path(eat), params: { rating: 5 }
    patch submit_votes_event_path(@event)
    assert @event.reload.vote_closed?
    follow_redirect!
    assert_match "Everyone has voted", response.body
    assert_select ".vote-step-done", 3
    assert_select ".vote-step-done .vote-step-label", "Voted"
    assert_select ".vote-step-active .vote-step-label", "Preparing plan" # the AI builds the plan
    assert_select ".person-status .status-ok", "Voted" # organizer
  end

  test "removing the last member who hadn't voted closes the vote" do
    @event.preferences.create!(user: @guest)
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    @event.preferences.find_by(user: @org).update!(voted_at: 1.minute.ago)

    sign_in @org
    delete invitation_path(@event.invitations.find_by(user: @guest))
    assert @event.reload.vote_closed?
  end

  test "removing someone before the vote is launched doesn't start or close anything" do
    @event.preferences.create!(user: @guest)
    sign_in @org
    delete invitation_path(@event.invitations.find_by(user: @guest))
    assert_not @event.reload.vote_launched?
  end

  test "only the organizer gets the button" do
    @event.preferences.create!(user: @guest)
    sign_in @guest
    get event_path(@event)
    assert_select "input[value='Launch the vote']", 0
    assert_match "to launch the vote", response.body

    patch launch_vote_event_path(@event), params: { hours: 12 }
    assert_nil @event.reload.vote_deadline
  end

  test "organizer launches the vote with a deadline in hours" do
    @event.preferences.create!(user: @guest)
    sign_in @org

    freeze_time do
      assert_enqueued_with(job: GenerateSuggestionsJob) do
        patch launch_vote_event_path(@event), params: { hours: 12 }
      end
      assert_redirected_to event_path(@event)
      assert_equal 12.hours.from_now, @event.reload.vote_deadline
    end

    get event_path(@event)
    assert_match "preparing the suggestions", response.body
    assert_select "input[value='Launch the vote']", 0
  end

  test "tracker avatars: who has shared their profile, then who has voted" do
    sign_in @org
    get event_path(@event)
    assert_select ".tracker-avatar.is-done#tracker_avatar_#{@org.id} .tracker-avatar-check", 1
    assert_select ".tracker-avatar.is-waiting#tracker_avatar_#{@guest.id}", 1
    assert_select ".tracker-avatar-check", 1

    @event.preferences.create!(user: @guest)
    get event_path(@event) # all shared, waiting for the launch
    assert_select ".tracker-avatar.is-done", 2

    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    @event.preferences.find_by(user: @guest).update!(voted_at: Time.current)
    get event_path(@event)
    assert_select ".tracker-avatars[aria-label='Votes submitted']"
    assert_select ".tracker-avatar.is-done#tracker_avatar_#{@guest.id}", 1
    assert_select ".tracker-avatar.is-waiting#tracker_avatar_#{@org.id}", 1
  end

  test "while the AI looks for places, the members' avatars orbit the logo" do
    @event.preferences.create!(user: @guest)
    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "generating", suggestions_started_at: Time.current)
    sign_in @org
    get event_path(@event)
    assert_select ".ai-orbit .ai-logo-drawing", 1
    assert_select ".ai-orbit .ai-orbit-avatar", 2
    assert_select ".tracker-avatars", 0
  end

  test "while the AI builds the plan, the voted places' photos scroll by with their average" do
    @event.preferences.create!(user: @guest)
    @event.update_columns(vote_deadline: 1.minute.ago, suggestions_status: "ready")
    mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat", photo_url: "https://example.com/mezze.jpg")
    tate = @event.suggestions.create!(name: "Tate Modern", kind: "activity", photo_url: "https://example.com/tate.jpg")
    @event.suggestions.create!(name: "No Photo", kind: "eat").votes.create!(user: @org, rating: 5)
    @event.suggestions.create!(name: "Not Rated", kind: "eat", photo_url: "https://example.com/x.jpg")
    mezze.votes.create!(user: @org, rating: 4)
    mezze.votes.create!(user: @guest, rating: 5)
    tate.votes.create!(user: @org, rating: 3)
    sign_in @org
    get event_path(@event)
    names = css_select(".photo-strip-name").map { |n| n.text.strip }
    assert_equal ["Mezze Lane", "Tate Modern"], names.uniq # best average first, only voted places with a photo
    assert_select ".photo-strip-tile", 12 # repeated to fill the loop (6), twice
    assert_select ".photo-strip-stars", text: "★ 4.5", minimum: 1

    @event.create_result!(content: "Day 1: lunch at Mezze Lane")
    get event_path(@event)
    assert_select ".photo-strip", 0
  end

  test "the tracker highlights the current step" do
    sign_in @org
    get event_path(@event)
    labels = -> { css_select(".vote-step-label").map { |l| l.text.strip } }
    assert_select ".vote-step", 4
    assert_equal ["Sharing profile", "AI finding", "Voting", "Preparing plan"], labels.()
    assert_select ".vote-step-active .vote-step-label", "Sharing profile"

    @event.preferences.create!(user: @guest)
    get event_path(@event) # waiting for the organizer to launch: no step in progress
    assert_select ".vote-step-done .vote-step-label", "All profiles shared"
    assert_select ".vote-step-active", 0
    assert_select "input[value='Launch the vote']", 1

    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "generating", suggestions_started_at: Time.current)
    get event_path(@event)
    assert_select ".vote-step-active .vote-step-label", "AI finding"

    @event.update_columns(vote_deadline: 12.hours.from_now, suggestions_status: "ready")
    @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    get event_path(@event)
    assert_equal ["All profiles shared", "AI's suggestions", "Voting", "Preparing plan"], labels.()
    assert_select ".vote-step-active .vote-step-label", "Voting"
    assert_match "Vote open", response.body

    @event.update_column(:vote_deadline, 1.minute.ago)
    get event_path(@event)
    assert_select ".vote-step-active .vote-step-label", "Preparing plan" # no rating: no plan
    assert_select "a[href=?]", event_result_path(@event), 0

    @event.create_result!(content: "Day 1: lunch at Mezze Lane")
    get event_path(@event)
    assert_select ".vote-step-done", 4
    assert_equal ["All profiles shared", "AI's suggestions", "Voted", "Plan decided"], labels.()
    assert_select "a[href=?]", event_result_path(@event), "LET'S GO !!!"
  end

  test "plan decided: a boarding pass with a stamp, the members jumping and confetti, only at that step" do
    @event.update!(destination: "Paris, France")
    @event.invitations.find_by(user: @guest).update!(status: "accepted")
    @event.preferences.create!(user: @guest)
    @event.update_columns(vote_deadline: 1.minute.ago, suggestions_status: "ready")
    mezze = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    sign_in @org

    get event_path(@event)
    assert_select ".boarding-pass", 0
    assert_select ".confetti", 0

    @event.create_result!(content: "Day 1", plan: { "days" => [{ "date" => @event.time_from.to_date.iso8601,
      "steps" => [{ "suggestion_id" => mezze.id, "start" => "12:30", "end" => "13:45" }] }], "left_out" => [] })
    mezze.votes.create!(user: @org, rating: 5)
    get event_path(@event)
    assert_select ".vote-tracker-title", "Your plan is ready 🎉"
    assert_select ".vote-tracker .confetti[aria-hidden=true] .confetti-piece", 30
    assert_select ".boarding-pass" do
      assert_select ".boarding-pass-destination", /Paris/
      assert_select ".boarding-pass-country", "France"
      assert_select ".boarding-pass-info dd", /1 place/
      assert_select ".boarding-pass-stamp", "Plan decided ✓"
      assert_select ".boarding-avatars .boarding-avatar", 2
      assert_select ".boarding-avatar .visually-hidden", "Hugo"
    end
  end

  test "rejects an invalid number of hours" do
    @event.preferences.create!(user: @guest)
    sign_in @org
    patch launch_vote_event_path(@event), params: { hours: 0 }
    assert_redirected_to event_path(@event)
    assert_nil @event.reload.vote_deadline
  end

  test "votes are refused after the deadline" do
    suggestion = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    @event.update!(vote_deadline: 1.minute.ago)
    sign_in @guest
    assert_no_difference "Vote.count" do
      post suggestion_votes_path(suggestion), params: { rating: 5 }
    end
  end
end
