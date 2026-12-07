class ProfilesController < ApplicationController
  before_action :set_profile

  # GET /profile
  def show
  end

  # PATCH /profile
  # Saves the preferences (name, email, password and picture are in My account)
  def update
    if @profile.update(profile_params)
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
