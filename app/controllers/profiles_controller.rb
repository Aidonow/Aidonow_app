class ProfilesController < ApplicationController
  before_action :set_profile

  # GET /profile
  def show
  end

  # PATCH /profile
  def update
    if @profile.update(profile_params)
      redirect_to profile_path, notice: "Profile saved. It will pre-fill your next trips.", status: :see_other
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
    params.require(:preference).permit(:budgets, constraints: [], interests: [], foods: {})
  end
end
