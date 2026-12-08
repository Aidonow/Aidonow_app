# Stands in for PlacePhotoFinder so tests never call Google. Answers from a hash { query => place }, nil otherwise.
class FakePhotoFinder
  attr_reader :queries

  def initialize(places = {})
    @places = places
    @queries = []
  end

  def call(query)
    @queries << query
    @places[query]
  end
end
