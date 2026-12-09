# GET /destinations?q=hano — destination suggestions for the trip form (place-search controller)
class DestinationsController < ApplicationController
  class_attribute :autocomplete_builder, default: -> { DestinationAutocomplete.new }

  def index
    skip_policy_scope # nothing from the database: any signed-in user can search a city
    render json: autocomplete_builder.call.call(params[:q])
  end
end
