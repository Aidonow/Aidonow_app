# Groups the places of a plan into zones of places close to each other, from their Google positions,
# so the AI can plan each day around a zone instead of guessing distances from area names
# ("1st arrondissement" and "7th arrondissement" look far apart, the Louvre and Orsay are 800 m away).
#
#   zones = PlaceZones.new(suggestions)
#   zones.zones                 # => [Zone(letter: "A", suggestions: [...]), ...] in the order of the list
#   zones.zone_of(suggestion)   # => Zone, nil when Google couldn't locate it
#   zones.distance_km(a, b)     # => walking-ish distance between the closest places of two zones
#
# A zone is never wider than MAX_WIDTH_KM between its two furthest places: in a dense city centre,
# grouping place by place would otherwise chain the whole city into one zone.
class PlaceZones
  MAX_WIDTH_KM = 1.5

  Zone = Struct.new(:letter, :suggestions) do
    # The area most of its places are in ("Montmartre"), as the AI wrote it
    def name = suggestions.map(&:area).compact_blank.tally.max_by(&:last)&.first
  end

  attr_reader :zones, :unlocated

  def initialize(suggestions)
    located, @unlocated = suggestions.partition { |s| s.latitude && s.longitude }
    groups = cluster(located)
    @zones = groups.each_with_index.map { |group, i| Zone.new(letter: letter(i), suggestions: group) }
    @by_id = @zones.flat_map { |zone| zone.suggestions.map { |s| [s.id, zone] } }.to_h
  end

  def zone_of(suggestion) = @by_id[suggestion.id]

  def distance_km(zone, other)
    zone.suggestions.product(other.suggestions).map { |a, b| self.class.km(a, b) }.min
  end

  def self.km(a, b)
    PlacePhotoFinder.distance_km({ latitude: a.latitude, longitude: a.longitude },
                                 { latitude: b.latitude, longitude: b.longitude })
  end

  private

  # Joins the two groups that make the narrowest zone, again and again, while it stays under MAX_WIDTH_KM.
  # A plan has about 20 places: comparing every pair is quick.
  def cluster(places)
    order = places.each_with_index.to_h
    groups = places.map { |place| [place] }
    loop do
      best = nil
      groups.combination(2) do |a, b|
        width = width(a + b)
        best = [width, a, b] if width <= MAX_WIDTH_KM && (best.nil? || width < best.first)
      end
      break unless best

      _, a, b = best
      groups.delete(a)
      groups.delete(b)
      groups << a + b
    end
    # Zones in the order of the list (best score first), places too
    groups.map { |group| group.sort_by { |s| order[s] } }.sort_by { |group| order[group.first] }
  end

  def width(places)
    places.combination(2).map { |a, b| self.class.km(a, b) }.max || 0
  end

  def letter(index)
    index < 26 ? ("A".ord + index).chr : "Z#{index - 25}"
  end
end
