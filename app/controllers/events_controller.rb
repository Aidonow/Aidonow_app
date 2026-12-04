class EventsController < ApplicationController
  before_action :set_event, only: [:show, :edit, :update, :destroy, :launch_vote, :submit_votes]

  def show
    @event.plan_later! # the vote is over: the AI builds the plan (in case the deadline job didn't start it)
    @organizer = policy(@event).destroy?
    @invitations = @event.invitations.includes(:user).order(:created_at)
    @my_invitation = @invitations.find { |i| i.user == current_user }
    @my_preference = @event.shared_preferences.find_by(user: current_user)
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

  # PATCH /events/:id/launch_vote  params: { hours: 24 }
  def launch_vote
    hours = params[:hours].to_i
    unless Event::VOTE_HOURS.cover?(hours)
      return redirect_to @event, alert: "Pick a deadline between 1 and #{Event::VOTE_HOURS.max} hours.", status: :see_other
    end

    @event.launch_vote!(hours)
    redirect_to @event, notice: "The vote is open for #{helpers.pluralize(hours, 'hour')}.", status: :see_other
  end

  # PATCH /events/:id/submit_votes
  def submit_votes
    @event.submit_votes!(current_user)
    notice = @event.vote_closed? ? "Everyone has voted, the vote is closed!" : "Your votes are in."
    redirect_to @event, notice: notice, status: :see_other
  end

  private

  def set_event
    @event = Event.find(params[:id])
    authorize @event
  end

  def event_params
    params.require(:event).permit(:title, :category, :destination, :time_from, :time_to, kinds: [])
  end
end
