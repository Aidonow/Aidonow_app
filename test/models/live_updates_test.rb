require "test_helper"
require "turbo/broadcastable/test_helper"

# Every change that shows on an event's pages sends a "refresh" to that event's stream
class LiveUpdatesTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper
  include ActiveJob::TestHelper

  setup do
    @org = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @guest = User.create!(username: "Hugo", email: "hugo@test.io", password: "secret123")
    @event = @org.events.create!(destination: "London", category: "trip",
                                 time_from: 3.days.from_now, time_to: 4.days.from_now)
  end

  def assert_refreshes(&block)
    capture_turbo_stream_broadcasts(@event) { } # start clean
    broadcasts = capture_turbo_stream_broadcasts(@event, &block)
    assert broadcasts.any? { |b| b["action"] == "refresh" }, "expected a refresh of the event's pages"
  end

  test "inviting, accepting and removing someone refreshes the pages" do
    invitation = nil
    assert_refreshes { invitation = @event.invitations.create!(user: @guest) }
    assert_refreshes { invitation.update!(status: "accepted") }
    assert_refreshes { invitation.destroy }
  end

  test "sharing a profile and submitting votes refresh the pages" do
    preference = nil
    assert_refreshes { preference = @event.preferences.create!(user: @org) }
    assert_refreshes { preference.update!(voted_at: Time.current) }
  end

  test "a profile preference (no event) refreshes nothing" do
    assert_nothing_raised { @org.preferences.create!(event: nil) }
  end

  test "launching the vote refreshes the pages and schedules a refresh at the deadline" do
    assert_refreshes { @event.launch_vote!(24) }
    assert_enqueued_with(job: VoteDeadlineJob, args: [@event])
  end

  test "at the deadline, the job refreshes the pages" do
    @event.update_columns(vote_deadline: 1.minute.ago)
    assert_refreshes { VoteDeadlineJob.perform_now(@event) }
  end

  test "a vote (stars) does not refresh everyone's page" do
    suggestion = @event.suggestions.create!(name: "Mezze Lane", kind: "eat")
    assert_no_turbo_stream_broadcasts(@event) { suggestion.votes.create!(user: @org, rating: 4) }
  end
end
