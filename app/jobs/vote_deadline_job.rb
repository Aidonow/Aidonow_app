# Nothing changes in the database when the deadline passes:
# this job, scheduled when the vote opens, refreshes the open pages at that moment.
class VoteDeadlineJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError # the event was deleted

  def perform(event)
    event.refresh_pages if event.vote_closed?
  end
end
