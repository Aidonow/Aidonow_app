class ResultsController < ApplicationController
  before_action :authenticate_user!

  def show
    @event = Event.find(params[:event_id])
    authorize @event, :show? # only participants see the result
    @result = @event.result
  end
end
