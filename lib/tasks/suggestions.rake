namespace :suggestions do
  desc "Adds the Google position (and photo when missing) to suggestions that have none. Never removes anything."
  task locate: :environment do
    finder = PlacePhotoFinder.new
    abort "GOOGLE_MAPS_API_KEY is missing in .env" if ENV["GOOGLE_MAPS_API_KEY"].blank?

    Event.where(id: Suggestion.where(latitude: nil).select(:event_id)).find_each do |event|
      near = finder.locate(event.destination)
      event.suggestions.where(latitude: nil).includes(:event).find_each do |suggestion|
        result = finder.call(suggestion.places_query, name: suggestion.name, near: near,
                             kind: suggestion.kind, city: event.destination)
        if result.found?
          # Only fills in what is missing: a photo already shown stays the same
          kept = %i[google_place_id photo_url photo_attribution].select { |column| suggestion[column].present? }
          suggestion.update_columns(result.to_columns.compact.except(*kept))
          puts "📍 #{event.destination}: #{suggestion.name}"
        else
          puts "·  #{event.destination}: #{suggestion.name} (#{result.status}: #{result.reason})"
        end
      end
    end
  end
end
