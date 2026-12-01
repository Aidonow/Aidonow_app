class ApplicationController < ActionController::Base
  include Pundit::Authorization

  before_action :authenticate_user!

  # Pundit: allow-list approach
  after_action :verify_authorized, if: -> { action_name != "index" && !skip_pundit? }
  after_action :verify_policy_scoped, if: -> { action_name == "index" && !skip_pundit? }

  rescue_from Pundit::NotAuthorizedError, with: :user_not_authorized

  private

  # After login, land on home — except for invite links (/join/:token),
  # which must resume so the guest joins the trip.
  def after_sign_in_path_for(resource)
    stored = stored_location_for(resource)
    stored&.start_with?("/join/") ? stored : root_path
  end

  def user_not_authorized
    flash[:alert] = "You are not authorized to perform this action."
    redirect_back_or_to(root_path, status: :see_other)
  end

  def skip_pundit?
    devise_controller? || params[:controller] =~ /(^(rails_)?admin)|(^pages$)/
  end
end
