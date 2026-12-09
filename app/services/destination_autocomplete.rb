# Destination suggestions while the organizer types (trip form), from Google Places Autocomplete (New).
# Only cities, districts, counties, regions and countries. Needs GOOGLE_MAPS_API_KEY. Never raises: [] on error.
#
#   DestinationAutocomplete.new.call("hano")
#   # => [{ name: "Hanoi", context: "Vietnam", value: "Hanoi, Vietnam" }, ...]
#
# Billed per request (Autocomplete Requests: 10,000 free a month, then about $2.83 per 1000):
# no session token, as a session is only free when it ends with Place Details, which we don't need.
require "net/http"

class DestinationAutocomplete
  URL = URI("https://places.googleapis.com/v1/places:autocomplete")
  FIELDS = "suggestions.placePrediction.text.text,suggestions.placePrediction.structuredFormat"
  TYPES = %w[locality sublocality_level_1 administrative_area_level_2 administrative_area_level_1 country].freeze
  TIMEOUT = 3 # seconds: a late suggestion is useless, the organizer can type the destination by hand
  MIN_LENGTH = 2

  def initialize(api_key: ENV["GOOGLE_MAPS_API_KEY"])
    @api_key = api_key
  end

  def call(query)
    query = query.to_s.strip
    return [] if @api_key.blank? || query.length < MIN_LENGTH

    places(request(query))
  rescue StandardError => e
    Rails.logger.warn("[DestinationAutocomplete] #{e.class}: #{e.message}")
    []
  end

  private

  def request(query)
    post = Net::HTTP::Post.new(URL, "Content-Type" => "application/json",
                                    "X-Goog-Api-Key" => @api_key, "X-Goog-FieldMask" => FIELDS)
    post.body = { input: query, includedPrimaryTypes: TYPES, languageCode: "en" }.to_json
    response = Net::HTTP.start(URL.host, URL.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(post)
    end
    raise "HTTP #{response.code}: #{response.body.to_s[0, 200]}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end

  def places(json)
    Array(json["suggestions"]).filter_map do |s|
      p = s["placePrediction"] or next
      name = p.dig("structuredFormat", "mainText", "text").presence or next
      { name: name, context: p.dig("structuredFormat", "secondaryText", "text").to_s,
        value: p.dig("text", "text").presence || name }
    end.uniq { |p| p[:value] }
  end
end
