class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

  def home
    return unless user_signed_in?

    # Last updated first, in each group. Trips happening now: on top, without a title (their badge says it)
    events = policy_scope(Event).preload(:user, invitations: :user).order(updated_at: :desc)
    @now, events = events.partition(&:ongoing?)
    @upcoming, @history = events.partition(&:upcoming?)
  end
end
