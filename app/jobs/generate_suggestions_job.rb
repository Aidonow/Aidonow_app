# Runs the AI in the background (it can take 20-60 s), then tells the open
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
  end
end
