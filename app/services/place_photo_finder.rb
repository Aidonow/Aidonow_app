# Finds a suggestion on Google Places (API "Places API (New)") and returns its id and a photo.
# Needs GOOGLE_MAPS_API_KEY in .env. Never raises: no key, no match or a network error gives nil,
# and the card keeps its gradient + emoji cover.
#
#   PlacePhotoFinder.new.call("Borough Market, Southwark, London")
#   # => { place_id: "ChIJ...", photo_url: "https://lh3.googleusercontent.com/...", photo_attribution: "Jane Doe" }
require "net/http"

class PlacePhotoFinder
  SEARCH_URL = URI("https://places.googleapis.com/v1/places:searchText")
  MEDIA_URL = "https://places.googleapis.com/v1/%<photo>s/media?maxWidthPx=%<width>d&skipHttpRedirect=true"
  PHOTO_WIDTH = 800 # px, enough for a card on a retina phone
  TIMEOUT = 5 # seconds per request

  def initialize(api_key: ENV["GOOGLE_MAPS_API_KEY"])
    @api_key = api_key
  end

  def call(query)
    return if @api_key.blank? || query.blank?

    place = search(query) or return
    photo = Array(place["photos"]).first
    result = { place_id: place["id"] }
    return result unless photo

    result.merge(
      photo_url: photo_uri(photo["name"]),
      photo_attribution: Array(photo["authorAttributions"]).filter_map { |a| a["displayName"] }.join(", ").presence
    )
  rescue StandardError => e
    Rails.logger.warn("[PlacePhotoFinder] #{query}: #{e.class}: #{e.message}")
    nil
  end

  private

  # First place matching the text; the field mask keeps the request in the cheapest billing tier possible
  def search(query)
    request = Net::HTTP::Post.new(SEARCH_URL, headers.merge(
      "Content-Type" => "application/json",
      "X-Goog-FieldMask" => "places.id,places.photos"
    ))
    request.body = { textQuery: query, pageSize: 1 }.to_json
    json(request, SEARCH_URL).fetch("places", []).first
  end

  # The public googleusercontent URL of the photo: the API key stays on the server
  def photo_uri(photo_name)
    uri = URI(format(MEDIA_URL, photo: photo_name, width: PHOTO_WIDTH))
    json(Net::HTTP::Get.new(uri, headers), uri)["photoUri"]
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
