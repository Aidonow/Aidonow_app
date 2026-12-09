# Checks a suggestion of the AI on Google Places (API "Places API (New)") and returns what Google knows:
# its id, a photo and its position. Needs GOOGLE_MAPS_API_KEY in .env. Never raises.
#
#   finder = PlacePhotoFinder.new
#   near = finder.locate("Lyon")                         # => { latitude: 45.76, longitude: 4.83, max_km: 30 }
#   finder.call("Café Comptoir Abel, Ainay, Lyon", name: "Café Comptoir Abel", near: near, kind: "eat", city: "Lyon")
#   # => Result(status: :found, place_id: "ChIJ...", photo_url: "https://lh3...", latitude: 45.75, ...)
#
# The AI can invent a place or get it wrong, and Google always answers with its best guess.
# So a result is only trusted when it is the same place:
#   :found    → near the destination, a name in common with the AI's (the city's name doesn't count),
#               a place to eat for a restaurant, not closed for good
#   :rejected → Google found nothing, or something else (too far, another name, closed)
#   :unknown  → we could not check (no key, network error, quota): the caller keeps the place
require "net/http"

class PlacePhotoFinder
  SEARCH_URL = URI("https://places.googleapis.com/v1/places:searchText")
  MEDIA_URL = "https://places.googleapis.com/v1/%<photo>s/media?maxWidthPx=%<width>d&skipHttpRedirect=true"
  # types: same price (Text Search Pro) as the photos and the position already asked
  FIELDS = "places.id,places.displayName,places.location,places.businessStatus,places.photos,places.types"
  PHOTO_WIDTH = 800 # px, enough for a card on a retina phone
  TIMEOUT = 5 # seconds per request
  MAX_DISTANCE_KM = 30 # from a city: further away, it is another place (a region allows more, see #locate)
  BIAS_MAX_METERS = 50_000 # the largest search circle Google accepts
  # Words that say what a place is, not which one: "Musée d'Orsay" and "Orsay Museum" share "orsay",
  # but "Le Bouchon Imaginaire" and "Daniel et Denise – Bouchon Lyonnais" only share a kind of restaurant
  GENERIC_WORDS = %w[
    the and les des aux une chez restaurant resto cafe coffee bar pub brasserie bistro bistrot bouchon
    trattoria pizzeria osteria taverna tapas sushi ramen creperie boulangerie patisserie bakery kitchen grill
    diner food hall halles wine cave tea club lounge hotel
    museum musee museo gallery galerie park parc garden gardens jardin market marche church eglise basilica
    basilique cathedral cathedrale square place street rue avenue house maison
    nha hang quan bao tang bai bien vuon quoc gia cho
  ].to_set.freeze # last line, Vietnamese: restaurant, eatery, museum, beach, national park, market
  # Google types of a place to eat or drink; any "..._restaurant" type counts too
  FOOD_TYPES = %w[
    restaurant food cafe coffee_shop bar pub wine_bar bakery meal_takeaway meal_delivery food_court
    ice_cream_shop dessert_shop tea_house confectionery bistro diner brunch_restaurant
  ].to_set.freeze

  Result = Struct.new(:status, :place_id, :photo_url, :photo_attribution, :latitude, :longitude, :reason,
                      keyword_init: true) do
    def found? = status == :found
    def rejected? = status == :rejected

    # What a found place stores on its suggestion
    def to_columns
      { google_place_id: place_id, photo_url: photo_url, photo_attribution: photo_attribution,
        latitude: latitude, longitude: longitude }
    end
  end

  def initialize(api_key: ENV["GOOGLE_MAPS_API_KEY"])
    @api_key = api_key
  end

  # Where the destination is, to look for its places around it, and how far from its centre a place
  # can be: 30 km for a city, more for a region ("Nghe An province" is 259 km across). nil when unknown.
  def locate(query)
    return if @api_key.blank? || query.blank?

    place = search(query, fields: "places.location,places.viewport") or return
    center = position(place) or return
    center.merge(max_km: [MAX_DISTANCE_KM, (self.class.width_km(place["viewport"]) / 2) + 10].max.round)
  rescue StandardError => e
    Rails.logger.warn("[PlacePhotoFinder] destination #{query}: #{e.class}: #{e.message}")
    nil
  end

  # kind: the suggestion's kind ("eat" must be a place to eat); city: the destination, whose words
  # don't make two names the same ("Hippopotamus Orléans" is not "Remorquage Auto Orleans 45")
  def call(query, name:, near: nil, kind: nil, city: nil)
    return Result.new(status: :unknown, reason: "no API key") if @api_key.blank? || query.blank?

    place = search(query, near: near) or return Result.new(status: :rejected, reason: "not on Google Maps")
    found = position(place)
    reason = rejection(place, found, name: name, near: near, kind: kind, city: city)
    return Result.new(status: :rejected, reason: reason) if reason

    photo = Array(place["photos"]).first
    Result.new(
      status: :found, place_id: place["id"], **found.to_h,
      photo_url: (photo_uri(photo["name"]) if photo),
      photo_attribution: Array(photo&.dig("authorAttributions")).filter_map { |a| a["displayName"] }.join(", ").presence
    )
  rescue StandardError => e
    Rails.logger.warn("[PlacePhotoFinder] #{query}: #{e.class}: #{e.message}")
    Result.new(status: :unknown, reason: e.message)
  end

  # True when the two names share a word that is not generic, accents and case left aside.
  # The words of the city don't count. A name made only of generic words ("Le Bar") cannot be compared:
  # the position decides.
  def self.same_name?(ai_name, google_name, city: nil)
    ignored = words(city)
    ai, google = words(ai_name) - ignored, words(google_name) - ignored
    ai.empty? || google.empty? || ai.intersect?(google)
  end

  def self.food?(types)
    Array(types).any? { |type| FOOD_TYPES.include?(type) || type.end_with?("_restaurant") }
  end

  # Accents removed in any language: "Cửa Lò" → "cua lo" (I18n.transliterate alone doesn't know "ử")
  def self.words(text)
    plain = text.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").tr("đĐøØłŁ", "dDoOlL")
    I18n.transliterate(plain).downcase.scan(/[a-z0-9]+/).reject { |w| w.size < 3 || GENERIC_WORDS.include?(w) }.to_set
  end

  # Diagonal of a Google viewport, in km (0 when unknown)
  def self.width_km(viewport)
    low, high = viewport&.values_at("low", "high")
    return 0 unless low && high

    distance_km({ latitude: low["latitude"], longitude: low["longitude"] },
                { latitude: high["latitude"], longitude: high["longitude"] })
  end

  # Great-circle distance between two { latitude:, longitude: }, in km
  def self.distance_km(from, to)
    rad = Math::PI / 180
    dlat = (to[:latitude] - from[:latitude]) * rad
    dlng = (to[:longitude] - from[:longitude]) * rad
    a = Math.sin(dlat / 2)**2 + Math.cos(from[:latitude] * rad) * Math.cos(to[:latitude] * rad) * Math.sin(dlng / 2)**2
    6371 * 2 * Math.asin(Math.sqrt(a))
  end

  private

  def rejection(place, found, name:, near:, kind:, city:)
    google_name = place.dig("displayName", "text")
    if place["businessStatus"] == "CLOSED_PERMANENTLY"
      "closed for good"
    elsif near && found && self.class.distance_km(near, found) > near.fetch(:max_km, MAX_DISTANCE_KM)
      "#{self.class.distance_km(near, found).round} km from the destination"
    elsif google_name && !self.class.same_name?(name, google_name, city: city)
      "Google found \"#{google_name}\""
    elsif kind == "eat" && place["types"] && !self.class.food?(place["types"])
      "Google found \"#{google_name}\", not a place to eat"
    end
  end

  # First place matching the text, looked for around the destination when we know where it is
  def search(query, near: nil, fields: FIELDS)
    request = Net::HTTP::Post.new(SEARCH_URL, headers.merge("Content-Type" => "application/json",
                                                            "X-Goog-FieldMask" => fields))
    body = { textQuery: query, pageSize: 1 }
    if near
      radius = [near.fetch(:max_km, MAX_DISTANCE_KM) * 1000.0, BIAS_MAX_METERS].min
      body[:locationBias] = { circle: { center: near.slice(:latitude, :longitude), radius: radius } }
    end
    request.body = body.to_json
    json(request, SEARCH_URL).fetch("places", []).first
  end

  def position(place)
    location = place["location"] or return
    { latitude: location["latitude"], longitude: location["longitude"] }
  end

  # The public googleusercontent URL of the photo: the API key stays on the server.
  # A photo that fails does not make the place unknown: the card keeps its emoji.
  def photo_uri(photo_name)
    uri = URI(format(MEDIA_URL, photo: photo_name, width: PHOTO_WIDTH))
    json(Net::HTTP::Get.new(uri, headers), uri)["photoUri"]
  rescue StandardError => e
    Rails.logger.warn("[PlacePhotoFinder] photo #{photo_name}: #{e.class}: #{e.message}")
    nil
  end

  def headers
    { "X-Goog-Api-Key" => @api_key }
  end

  def json(request, uri)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request)
    end
    raise "HTTP #{response.code}: #{response.body.to_s[0, 200]}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end
