class EventsController < ApplicationController
  before_action :set_event, only: [:show, :edit, :update, :destroy]

  def show
    @organizer = policy(@event).destroy?
    @invitations = @event.invitations.includes(:user).order(:created_at)
    @my_invitation = @invitations.find { |i| i.user == current_user }
    @my_preference = @event.preferences.find_by(user: current_user)
  end

  def new
    @event = Event.new
    authorize @event
  end

  def create
    @event = current_user.events.new(event_params)
    authorize @event
    if @event.save
      redirect_to @event, notice: "Event created!"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @event.update(event_params)
      redirect_to @event, notice: "Trip updated.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @event.destroy
    redirect_to root_path, notice: "Trip deleted.", status: :see_other
  end

  private

  def set_event
    @event = Event.find(params[:id])
    authorize @event
  end

  def event_params
    params.require(:event).permit(:title, :category, :destination, :time_from, :time_to)
  end
end
