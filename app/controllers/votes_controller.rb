class VotesController < ApplicationController
  # POST /suggestions/:suggestion_id/votes  params: { rating: 1..5 } (stars)
  # Rating the same suggestion again changes your rating.
  # From the deck (JavaScript, JSON): 204, the card flies away without reloading the page.
  # Without JavaScript: back to the deck, which shows the next card (or the recap).
  def create
    @suggestion = Suggestion.find(params[:suggestion_id])
    @event = @suggestion.event
    @vote = @suggestion.votes.find_or_initialize_by(user: current_user)
    @vote.rating = params[:rating].to_i
    authorize @vote

    saved = @vote.save
    respond_to do |format|
      format.json { head(saved ? :no_content : :unprocessable_entity) }
      format.html { redirect_to event_suggestions_path(@event), status: :see_other }
    end
  end
end
