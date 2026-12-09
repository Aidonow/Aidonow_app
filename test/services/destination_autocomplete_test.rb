require "test_helper"

class DestinationAutocompleteTest < ActiveSupport::TestCase
  GOOGLE = {
    "suggestions" => [
      { "placePrediction" => { "text" => { "text" => "London, UK" },
                               "structuredFormat" => { "mainText" => { "text" => "London" }, "secondaryText" => { "text" => "UK" } } } },
      { "placePrediction" => { "text" => { "text" => "Paraguay" },
                               "structuredFormat" => { "mainText" => { "text" => "Paraguay" } } } },
      { "placePrediction" => { "text" => { "text" => "London, UK" },
                               "structuredFormat" => { "mainText" => { "text" => "London" }, "secondaryText" => { "text" => "UK" } } } },
      { "queryPrediction" => { "text" => { "text" => "london hotels" } } }
    ]
  }.freeze

  test "turns Google's suggestions into name, context and value, without duplicates" do
    places = DestinationAutocomplete.new(api_key: "k").send(:places, GOOGLE)
    assert_equal [{ name: "London", context: "UK", value: "London, UK" },
                  { name: "Paraguay", context: "", value: "Paraguay" }], places
  end

  test "no key or a too short query: nothing, without calling Google" do
    assert_equal [], DestinationAutocomplete.new(api_key: nil).call("London")
    assert_equal [], DestinationAutocomplete.new(api_key: "k").call("L")
  end

  test "a Google error gives no suggestion instead of raising" do
    finder = DestinationAutocomplete.new(api_key: "k")
    finder.define_singleton_method(:request) { |_q| raise "HTTP 403" }
    assert_equal [], finder.call("London")
  end
end
