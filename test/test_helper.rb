ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "support/fake_openai_client"
require_relative "support/fake_photo_finder"
require_relative "support/fake_route_finder"

# Tests never call Google (Places, Routes)
SuggestionsGenerator.photo_finder_builder = -> { FakePhotoFinder.new }
GenerateTripPlanJob.route_finder_builder = -> { FakeRouteFinder.new }
DestinationsController.autocomplete_builder = -> { ->(q) { q.to_s.start_with?("lon") ? [{ name: "London", context: "UK", value: "London, UK" }] : [] } }
# .env is loaded in tests too: the map view is off unless a test turns it on
ENV.delete("GOOGLE_MAPS_BROWSER_KEY")

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
