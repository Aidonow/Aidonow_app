# Finds a photo of a real place with the Google Places API (New).
#
#   PlacePhotoFinder.new.find("Mezze Lane, Bankside, London")
#   # => "https://lh3.googleusercontent.com/..." or nil
#
# Needs GOOGLE_PLACES_API_KEY (Google Cloud project with "Places API (New)" enabled).
# Without a key, or if anything goes wrong, it returns nil and the card keeps its emoji.
require "net/http"

class PlacePhotoFinder
  SEARCH_URL = URI("https://places.googleapis.com/v1/places:searchText")
  MEDIA_URL = "https://places.googleapis.com/v1/%<photo>s/media"
  MAX_WIDTH = 800
  TIMEOUT = 5 # seconds per request

  def initialize(api_key: ENV["GOOGLE_PLACES_API_KEY"])
    @api_key = api_key
  end

  def enabled?
    @api_key.present?
  end

  def find(query)
    return unless enabled?

    photo = first_photo_name(query)
    photo && photo_uri(photo)
  rescue StandardError => e
    Rails.logger.warn("[PlacePhotoFinder] #{query}: #{e.class}: #{e.message}")
    nil
  end

  private

  # 1. Text search → the best match's first photo, e.g. "places/ChIJ.../photos/AUc..."
  def first_photo_name(query)
    request = Net::HTTP::Post.new(SEARCH_URL)
    request["Content-Type"] = "application/json"
    request["X-Goog-Api-Key"] = @api_key
    request["X-Goog-FieldMask"] = "places.photos" # only ask (and pay) for what we use
    request.body = { textQuery: query, maxResultCount: 1 }.to_json

    data = send_request(SEARCH_URL, request)
    data.dig("places", 0, "photos", 0, "name")
  end

  # 2. Photo name → a public image URL (no API key inside, safe to show in the page)
  def photo_uri(photo_name)
    uri = URI(format(MEDIA_URL, photo: photo_name))
    uri.query = URI.encode_www_form(maxWidthPx: MAX_WIDTH, skipHttpRedirect: true)
    request = Net::HTTP::Get.new(uri)
    request["X-Goog-Api-Key"] = @api_key

    send_request(uri, request)["photoUri"]
  end

  def send_request(uri, request)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                                                   open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request)
    end
    raise "HTTP #{response.code}: #{response.body.to_s.truncate(200)}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end
