class VotesController < ApplicationController
  # POST /suggestions/:suggestion_id/votes  params: { rating: 1..5 } (stars)
  # Rating the same suggestion again changes your rating.
  def create
    @suggestion = Suggestion.find(params[:suggestion_id])
    @event = @suggestion.event
    @vote = @suggestion.votes.find_or_initialize_by(user: current_user)
    @vote.rating = params[:rating].to_i
    authorize @vote

    if @vote.save
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to event_suggestions_path(@event, kind: @suggestion.kind, anchor: helpers.dom_id(@suggestion)) }
      end
    else
      redirect_to event_suggestions_path(@event, kind: @suggestion.kind), alert: "Your vote could not be saved."
    end
  end
end
