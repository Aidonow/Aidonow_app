class SuggestionsController < ApplicationController
  before_action :set_event

  # GET /events/:event_id/suggestions?kind=eat|visit&card=3   or   ?card=recap
  # Flash cards, one pile per tab (Eat / Visit), in the order of the trip's schedule.
  # Without ?card: the first card the user hasn't rated yet.
  def index
    authorize @event, :show? # only participants see the suggestions

    @suggestions = policy_scope(@event.ordered_suggestions).includes(:votes).to_a
    @deck = FlashCards.new(@suggestions, current_user)
    @locked = @event.vote_closed? || @event.voted?(current_user)
    @kind, @position = current_card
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

  # [kind, 1-based position in its pile]; position nil → the recap
  def current_card
    kind = Suggestion::KINDS.include?(params[:kind]) ? params[:kind] : nil
    return [kind, nil] if @locked || params[:card] == "recap"

    if kind
      pile = @deck.pile(kind)
      return [kind, nil] if pile.empty?
      return [kind, params[:card].to_i.clamp(1, pile.size)] if params[:card].present?

      return [kind, @deck.first_unrated(kind) || 1]
    end

    start = @deck.start
    start ? [start[:kind], start[:card]] : [nil, nil]
  end
end
