class ResultsController < ApplicationController
  before_action :authenticate_user!

  def show
    @event = Event.find(params[:event_id])
    authorize @event, :show? # only participants see the result

    # Like the vote: the page opens once the AI has built the plan (GenerateTripPlanJob)
    @result = @event.result
    return redirect_to event_path(@event), notice: "The plan isn't ready yet." unless @result

    @plan = ResultPlanBuilder.new(@event, ai_plan: @result.plan, routes: @result.routes)
  end
end
