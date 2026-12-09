# Asks Google (API "Routes API") for the real way between two places of the plan: duration, distance,
# the path to draw on the map and, by public transport, the lines to take. Needs GOOGLE_MAPS_API_KEY in .env.
# Never raises: a leg Google can't compute is left out, and the map joins its places with a straight line.
#
#   legs = ResultPlanBuilder.new(event, ai_plan: plan).legs
#   RouteFinder.new.call(legs)
#   # => { "12-15" => { "mode" => "transit", "seconds" => 1080, "meters" => 4200,
#   #                   "polyline" => "a~l~Fjk~uOw...", "lines" => ["Metro D"] } }
#
# The mode is the one the AI wrote in the plan ("~20 min by metro"). When Google finds nothing that way:
# by public transport, the trip date may be too far for the timetables, so it tries again for now; then on foot.
require "net/http"

class RouteFinder
  URL = URI("https://routes.googleapis.com/directions/v2:computeRoutes")
  FIELDS = %w[
    routes.duration routes.distanceMeters routes.polyline.encodedPolyline
    routes.legs.steps.transitDetails.transitLine.nameShort routes.legs.steps.transitDetails.transitLine.name
    routes.legs.steps.transitDetails.transitLine.vehicle.type
  ].join(",")
  GOOGLE_MODES = { "walk" => "WALK", "transit" => "TRANSIT", "drive" => "DRIVE" }.freeze
  # Google's vehicle types, in words the traveller knows; any other is a train
  VEHICLES = {
    "SUBWAY" => "Metro", "METRO_RAIL" => "Metro", "TRAM" => "Tram", "LIGHT_RAIL" => "Tram", "MONORAIL" => "Tram",
    "BUS" => "Bus", "INTERCITY_BUS" => "Bus", "TROLLEYBUS" => "Bus", "SHARE_TAXI" => "Bus", "FERRY" => "Ferry",
    "CABLE_CAR" => "Cable car", "GONDOLA_LIFT" => "Cable car", "FUNICULAR" => "Funicular"
  }.freeze
  THREADS = 8
  TIMEOUT = 8 # seconds per request

  # The way from a place to the next one. from/to: { latitude:, longitude: }; departure: a Time or nil
  Leg = Struct.new(:key, :from, :to, :mode, :departure, keyword_init: true)

  def initialize(api_key: ENV["GOOGLE_MAPS_API_KEY"])
    @api_key = api_key
  end

  # { leg key => route } for the legs Google found
  def call(legs)
    return {} if @api_key.blank? || legs.empty?

    legs.each_slice(THREADS).flat_map do |batch|
      batch.map { |leg| Thread.new { [leg.key, find(leg)] } }.map(&:value)
    end.select(&:last).to_h
  end

  def find(leg)
    attempts = [[leg.mode, leg.departure]]
    attempts << ["transit", nil] if leg.mode == "transit" && leg.departure
    attempts << ["walk", nil] unless leg.mode == "walk"
    attempts.each do |mode, departure|
      found = route(leg, mode, departure) and return found
    end
    nil
  rescue StandardError => e
    Rails.logger.warn("[RouteFinder] #{leg.key}: #{e.class}: #{e.message}")
    nil
  end

  private

  def route(leg, mode, departure)
    body = { origin: waypoint(leg.from), destination: waypoint(leg.to),
             travelMode: GOOGLE_MODES.fetch(mode, "WALK"), languageCode: "en" }
    # Only a future time: Google refuses most past ones, and without it the route is for now
    body[:departureTime] = departure.utc.iso8601 if mode == "transit" && departure&.future?
    found = search(body).fetch("routes", []).first or return

    lines = found.fetch("legs", []).flat_map { |l| l.fetch("steps", []) }
                 .filter_map { |step| line_name(step.dig("transitDetails", "transitLine")) }.uniq
    { "mode" => (lines.any? ? "transit" : mode.sub("transit", "walk")), # a "transit" route only on foot
      "seconds" => found["duration"].to_i, "meters" => found["distanceMeters"].to_i,
      "polyline" => found.dig("polyline", "encodedPolyline"), "lines" => lines }
  end

  # "Metro D", "Bus C3", "Tram T1"
  def line_name(line)
    return unless line

    name = line["nameShort"].presence || line["name"].presence or return
    vehicle = VEHICLES.fetch(line.dig("vehicle", "type").to_s, "Train")
    name.start_with?(vehicle) ? name : "#{vehicle} #{name}"
  end

  def waypoint(position)
    { location: { latLng: position } }
  end

  def search(body)
    request = Net::HTTP::Post.new(URL, "X-Goog-Api-Key" => @api_key, "Content-Type" => "application/json",
                                       "X-Goog-FieldMask" => FIELDS)
    request.body = body.to_json
    response = Net::HTTP.start(URL.host, URL.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request)
    end
    raise "HTTP #{response.code}: #{response.body.to_s[0, 200]}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end
