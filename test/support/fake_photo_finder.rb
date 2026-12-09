# Stands in for PlacePhotoFinder so tests never call Google.
# places: { query => result }, a result being a PlacePhotoFinder::Result or the hash of a found place.
# Any other query is :unknown, as when Google can't be reached: the place is kept as it is.
class FakePhotoFinder
  attr_reader :queries

  def initialize(places = {}, destination: nil)
    @places = places
    @destination = destination
    @queries = []
  end

  def locate(_query) = @destination

  def call(query, name:, near: nil, kind: nil, city: nil)
    @queries << query
    result = @places[query]
    case result
    when PlacePhotoFinder::Result then result
    when Hash then PlacePhotoFinder::Result.new(status: :found, **result)
    else PlacePhotoFinder::Result.new(status: :unknown)
    end
  end
end
