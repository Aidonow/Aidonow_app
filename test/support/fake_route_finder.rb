# Stands in for RouteFinder so tests never call Google.
# routes: { leg key => route }; any other leg is not found, as when Google can't be reached.
class FakeRouteFinder
  attr_reader :legs

  def initialize(routes = {})
    @routes = routes
    @legs = []
  end

  def call(legs)
    @legs.concat(legs)
    @routes.slice(*legs.map(&:key))
  end
end
