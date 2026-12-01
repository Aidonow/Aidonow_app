
class ResultsController < ApplicationController
    before_action :authenticate_user!

  def show
    @event = Event.find(params[:event_id])
    @result = @event.result
  end
end