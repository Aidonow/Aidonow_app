require "test_helper"

class PlaceZonesTest < ActiveSupport::TestCase
  Place = Struct.new(:id, :latitude, :longitude, :area, keyword_init: true)

  # Real positions in Paris
  LOUVRE = Place.new(id: 1, latitude: 48.8606, longitude: 2.3376, area: "1st arrondissement")
  ORSAY = Place.new(id: 2, latitude: 48.8600, longitude: 2.3266, area: "7th arrondissement")
  SACRE_COEUR = Place.new(id: 3, latitude: 48.8867, longitude: 2.3431, area: "Montmartre")
  PINK_MAMMA = Place.new(id: 4, latitude: 48.8817, longitude: 2.3379, area: "Pigalle")
  BASTILLE = Place.new(id: 5, latitude: 48.8532, longitude: 2.3692, area: "Bastille")
  CITE = Place.new(id: 6, latitude: 48.8554, longitude: 2.3450, area: "Île de la Cité")
  MARAIS = Place.new(id: 7, latitude: 48.8575, longitude: 2.3590, area: "Le Marais")
  GHOST = Place.new(id: 8, area: "Somewhere")

  test "places close to each other share a zone, even in two arrondissements: the Louvre and Orsay" do
    zones = PlaceZones.new([LOUVRE, SACRE_COEUR, ORSAY, PINK_MAMMA, GHOST])

    assert_equal [[1, 2], [3, 4]], zones.zones.map { |z| z.suggestions.map(&:id) }, "in the order of the list"
    assert_equal %w[A B], zones.zones.map(&:letter)
    assert_equal "A", zones.zone_of(ORSAY).letter
    assert_nil zones.zone_of(GHOST)
    assert_equal [GHOST], zones.unlocated
    assert_in_delta 2.3, zones.distance_km(zones.zones.first, zones.zones.last), 0.3
  end

  test "a zone never grows wider than 1.5 km, even when places follow each other across the city" do
    # Orsay → Louvre → Cité → Marais → Bastille: each about 1 km from the next one, 3 km end to end
    zones = PlaceZones.new([ORSAY, LOUVRE, CITE, MARAIS, BASTILLE])

    assert_operator zones.zones.size, :>, 1
    zones.zones.each do |zone|
      width = zone.suggestions.combination(2).map { |a, b| PlaceZones.km(a, b) }.max || 0
      assert_operator width, :<=, PlaceZones::MAX_WIDTH_KM
    end
  end

  test "a zone is named after the area most of its places are in" do
    other = Place.new(id: 9, latitude: 48.8866, longitude: 2.3432, area: "Montmartre")
    assert_equal "Montmartre", PlaceZones.new([PINK_MAMMA, SACRE_COEUR, other]).zones.first.name
  end
end
