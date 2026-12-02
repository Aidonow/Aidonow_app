class ResultsController < ApplicationController
  before_action :authenticate_user!

  def show
    @event = Event.find(params[:event_id])
    authorize @event, :show? # only participants see the result

    # Ranking of the votes + day-by-day programme (see ResultPlanBuilder)
    @plan = ResultPlanBuilder.new(@event)
    @submitted_count = @event.voted_count

    # The vote can close at the deadline without everyone voting: the plan shows anyway
    @result = @event.result || save_result
    @plan_ready = @result.present?
  end

  private

  # Saves the plan as the event's Result the first time it is displayed after the vote.
  # Refreshing the page reuses it (has_one + uniqueness validation: no duplicates).
  def save_result
    return unless @event.vote_closed? && @plan.any_rated?

    @event.create_result!(content: @plan.to_text)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    @event.reload.result # saved meanwhile by another member's request
  end
end
