class VotesController < ApplicationController
  # POST /suggestions/:suggestion_id/votes  params: { rating: 1..5 } (stars)
  # Rating the same suggestion again changes your rating.
  # Then shows the next card (see FlashCards#after), or the recap once everything is rated.
  def create
    @suggestion = Suggestion.find(params[:suggestion_id])
    @event = @suggestion.event
    @vote = @suggestion.votes.find_or_initialize_by(user: current_user)
    @vote.rating = params[:rating].to_i
    authorize @vote

    if @vote.save
      redirect_to event_suggestions_path(@event, **deck.after(@suggestion)), status: :see_other
    else
      redirect_to event_suggestions_path(@event, kind: @suggestion.kind, card: deck.position_of(@suggestion)),
                  alert: "Your vote could not be saved.", status: :see_other
    end
  end

  private

  def deck
    @deck ||= FlashCards.new(@event.ordered_suggestions.includes(:votes).to_a, current_user)
  end
end
