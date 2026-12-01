class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

      # GET /
  def home
    return unless user_signed_in?

    @organized_events = current_user.organized_events.order(time_from: :asc)
    @invited_events   = current_user.events.order(time_from: :asc)
    @pending_invitations = current_user.invitations.pending.includes(:event)
  end
end
