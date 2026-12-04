class PreferencesController < ApplicationController
  before_action :set_preference, only: [:edit, :update]

  def edit
  end

  # Sharing your profile also accepts a pending invitation
  def update
    if @preference.update(preference_params.merge(shared: true))
      @invitation&.update(status: "accepted") if @invitation&.pending?
      redirect_to @event, notice: "Your profile is shared with the AI.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # Withdraw your shared profile: it is hidden, not deleted, so sharing again
  # brings back the choices made for this event
  def destroy
    @event = Event.find(params[:event_id])
    @preference = @event.preferences.find_by!(user: current_user)
    authorize @preference
    @preference.update!(shared: false)
    redirect_to @event, notice: "Your profile is no longer shared.", status: :see_other
  end

  private

  def set_preference
    @event = Event.find(params[:event_id])
    @preference = @event.preferences.find_or_initialize_by(user: current_user)
    if @preference.new_record? && current_user.profile
      @preference.copy_profile(current_user.profile)
      @from_profile = true
    end
    @invitation = @event.invitations.find_by(user: current_user)
    authorize @preference
  end

  def preference_params
    params.require(:preference).permit(:budgets, :budget_amount, :budget_currency, :notes, :message, constraints: [], interests: [], eat_styles: [], activity_styles: [], foods: {})
  end
end
