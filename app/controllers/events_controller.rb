class EventsController < ApplicationController
  before_action :set_event, only: [:show, :destroy]

  def index
    events = policy_scope(Event).order(time_from: :desc)
    @events = events.where(user: current_user)
    @invited_events = events.where.not(user: current_user)
  end

  def show
    @organizer = policy(@event).destroy?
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

  def destroy
    @event.destroy
    redirect_to events_path, notice: "Event deleted.", status: :see_other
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
