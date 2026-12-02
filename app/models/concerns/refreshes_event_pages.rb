# Live updates: when this record changes, every open page of its event refreshes itself
# (shares, votes, invitations, vote steps...). Each browser re-renders its own page with its
# own session, so nothing private is broadcast — only a "refresh" signal.
module RefreshesEventPages
  extend ActiveSupport::Concern

  included do
    after_commit :refresh_event_pages
  end

  private

  def refresh_event_pages
    event&.refresh_pages # a profile preference has no event
  end
end
