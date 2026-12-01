class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

  def home
    return unless user_signed_in?

    events = policy_scope(Event).preload(:user, invitations: :user).order(:time_from)
    @upcoming, @history = events.partition(&:upcoming?)
    @history.reverse!
  end
end
