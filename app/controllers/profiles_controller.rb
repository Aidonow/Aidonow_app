class ProfilesController < ApplicationController
  before_action :set_profile

  # GET /profile
  def show
  end

  # PATCH /profile
  # Saves the name (on the user) and the profile together
  def update
    current_user.username = params[:username] if params.key?(:username)
    current_user.avatar = params[:avatar] if params.key?(:avatar)
    saved = ActiveRecord::Base.transaction do
      (current_user.save && @profile.update(profile_params)) || raise(ActiveRecord::Rollback)
    end
    if saved
      redirect_to root_path, notice: "Profile saved. It will pre-fill your next trips.", status: :see_other
    else
      render :show, status: :unprocessable_entity
    end
  end

  private

  def set_profile
    @profile = current_user.profile || current_user.preferences.new(event: nil)
    authorize @profile, policy_class: ProfilePolicy
  end

  def profile_params
    params.require(:preference).permit(:budgets, :budget_amount, :budget_currency, constraints: [], interests: [], foods: {})
  end
end
