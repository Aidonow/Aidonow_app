namespace :plans do
  desc "Computes the real ways between the places of the decided plans that have none " \
       "(FORCE=1: all of them; EVENT_ID=42 or 42,43: only those trips)."
  task routes: :environment do
    abort "GOOGLE_MAPS_API_KEY is missing in .env" if ENV["GOOGLE_MAPS_API_KEY"].blank?

    finder = RouteFinder.new
    results = ENV["FORCE"].present? ? Result.all : Result.where(routes: nil)
    results = results.where(event_id: ENV["EVENT_ID"].split(",")) if ENV["EVENT_ID"].present?
    results.includes(:event).find_each do |result|
      legs = ResultPlanBuilder.new(result.event, ai_plan: result.plan).legs
      next if legs.empty?

      routes = finder.call(legs)
      result.update!(routes: routes.presence)
      puts "#{result.event.destination}: #{routes.size}/#{legs.size} ways"
    end
  end
end
