# Runs the AI in the background (usually 10-30 s, see OPENAI_REASONING_EFFORT), then tells the open
# pages of the event to refresh through Turbo Streams.
class GenerateSuggestionsJob < ApplicationJob
  queue_as :default

  def perform(event)
    SuggestionsGenerator.new(event).call
    event.update_column(:suggestions_status, "ready")
  rescue StandardError => e
    Rails.logger.error("[GenerateSuggestionsJob] event #{event.id}: #{e.class}: #{e.message}")
    event.update_column(:suggestions_status, "failed")
  ensure
    event.refresh_pages
    notify(event)
  end

  private

  # Everyone can vote, or the organizer can try again
  def notify(event)
    if event.suggestions_failed?
      Notification.notify(event, "suggestions_failed", to: event.user)
    else
      Notification.notify(event, "suggestions_ready", to: event.members)
    end
  rescue StandardError => e
    Rails.logger.error("[GenerateSuggestionsJob] notify event #{event.id}: #{e.class}: #{e.message}")
  end
end
