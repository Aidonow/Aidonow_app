class ResultsController < ApplicationController
  before_action :authenticate_user!

  def show
    @event = Event.find(params[:event_id])
    unless @event.user_id == current_user.id ||
           Invitation.exists?(
             event_id: @event.id,
             user_id: current_user.id
           )
        head :forbidden
      return
    end
    @result = @event.result
  end
end
