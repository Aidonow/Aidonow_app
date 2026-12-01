class SuggestionsController < ApplicationController
  before_action :set_event

  # GET /events/:event_id/suggestions?kind=eat|visit
  def index
    authorize @event, :show? # only participants see the suggestions

    @kind = Suggestion::KINDS.include?(params[:kind]) ? params[:kind] : "eat"
    @suggestions = policy_scope(Suggestion).where(event: @event, kind: @kind)
                                           .includes(:event, :votes).order(:created_at)
    @can_generate = policy(Suggestion.new(event: @event)).create?
  end

  # POST /events/:event_id/suggestions — asks the AI for new suggestions
  def create
    authorize Suggestion.new(event: @event)

    unless @event.generating_suggestions?
      @event.update_column(:suggestions_status, "generating")
      GenerateSuggestionsJob.perform_later(@event)
    end
    redirect_to event_suggestions_path(@event), status: :see_other
  end

  private

  def set_event
    @event = Event.find(params[:event_id])
  end
end
