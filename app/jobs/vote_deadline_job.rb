# Scheduled when the vote opens: at the deadline, starts the AI trip plan and refreshes the open pages.
class VoteDeadlineJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError # the event was deleted

  def perform(event)
    return unless event.vote_closed?

    event.plan_later!
    event.refresh_pages
  end
end
