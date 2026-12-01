require "test_helper"

class PlacePhotoFinderTest < ActiveSupport::TestCase
  test "without an API key it is disabled and finds nothing, without any network call" do
    finder = PlacePhotoFinder.new(api_key: nil)
    assert_not finder.enabled?
    assert_nil finder.find("Tate Modern, London")
  end

  test "a network error returns nil instead of raising" do
    finder = PlacePhotoFinder.new(api_key: "test-key")
    finder.define_singleton_method(:send_request) { |*| raise SocketError, "offline" }
    assert_nil finder.find("Tate Modern, London")
  end

  test "returns the photo URL from the search and media answers" do
    finder = PlacePhotoFinder.new(api_key: "test-key")
    answers = [{ "places" => [{ "photos" => [{ "name" => "places/abc/photos/xyz" }] }] },
               { "photoUri" => "https://lh3.googleusercontent.com/photo" }]
    paths = []
    finder.define_singleton_method(:send_request) { |uri, _req| paths << uri.path; answers.shift }

    assert_equal "https://lh3.googleusercontent.com/photo", finder.find("Tate Modern, London")
    assert_equal ["/v1/places:searchText", "/v1/places/abc/photos/xyz/media"], paths
  end
end
