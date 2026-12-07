class PagesController < ApplicationController
  skip_before_action :authenticate_user!, only: [ :home ]

  def home
    return unless user_signed_in?

    # Last updated first, in both sections
    events = policy_scope(Event).preload(:user, invitations: :user).order(updated_at: :desc)
    @upcoming, @history = events.partition(&:upcoming?)
  end
end
