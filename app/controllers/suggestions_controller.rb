class SuggestionsController < ApplicationController
  before_action :set_event

  # GET /events/:event_id/suggestions               the deck: every card not rated yet
  # GET /events/:event_id/suggestions?view=recap    your stars for every card
  # GET /events/:event_id/suggestions?start=42      just that card, to change its stars (from the recap)
  # The recap also shows when everything is rated or the votes are locked.
  def index
    authorize @event, :show? # only participants see the suggestions

    @suggestions = policy_scope(@event.ordered_suggestions).includes(:votes).to_a
    @deck = FlashCards.new(@suggestions, current_user)
    @locked = @event.vote_closed? || @event.voted?(current_user)
    @cards = cards_to_show
  end

  # POST /events/:event_id/suggestions — asks the AI for new suggestions
  def create
    authorize Suggestion.new(event: @event)

    unless @event.generating_suggestions?
      @event.update_column(:suggestions_status, "generating")
      @event.refresh_pages # update_column skips the callbacks
      GenerateSuggestionsJob.perform_later(@event)
    end
    redirect_to event_suggestions_path(@event), status: :see_other
  end

  private

  def set_event
    @event = Event.find(params[:event_id])
  end

  # The cards of the deck; nil → the recap
  def cards_to_show
    return if @locked || params[:view] == "recap"

    card = @deck.find(params[:start]) if params[:start].present?
    @single = card.present?
    return [card] if card

    @deck.unrated_cards.presence
  end
end
