require "test_helper"

class RouteFinderTest < ActiveSupport::TestCase
  VIEUX_LYON = { latitude: 45.7639, longitude: 4.8275 }.freeze
  TETE_DOR = { latitude: 45.7772, longitude: 4.8556 }.freeze

  def leg(mode, departure: nil)
    RouteFinder::Leg.new(key: "1-2", from: VIEUX_LYON, to: TETE_DOR, mode: mode, departure: departure)
  end

  # Google stand-in: answers from the travel mode asked, records every request
  def finder(answers)
    finder = RouteFinder.new(api_key: "test")
    requests = []
    finder.define_singleton_method(:search) do |body|
      requests << body
      answer = answers.fetch(body[:travelMode], {})
      answer.is_a?(Exception) ? raise(answer) : answer
    end
    [finder, requests]
  end

  def route(seconds, *lines)
    steps = lines.map { |type, name| { "transitDetails" => { "transitLine" => { "nameShort" => name, "vehicle" => { "type" => type } } } } }
    { "routes" => [{ "duration" => "#{seconds}s", "distanceMeters" => 4200, "polyline" => { "encodedPolyline" => "abc" },
                     "legs" => [{ "steps" => [{}] + steps }] }] }
  end

  test "by public transport: the lines to take, at the time of the plan" do
    finder, requests = finder("TRANSIT" => route(1080, %w[SUBWAY D], %w[BUS C3], %w[SUBWAY D]))
    departure = 2.days.from_now

    found = finder.call([leg("transit", departure: departure)])
    assert_equal({ "1-2" => { "mode" => "transit", "seconds" => 1080, "meters" => 4200, "polyline" => "abc",
                              "lines" => ["Metro D", "Bus C3"] } }, found)
    assert_equal departure.utc.iso8601, requests.first[:departureTime]
    assert_equal({ location: { latLng: VIEUX_LYON } }, requests.first[:origin])
  end

  test "no timetable at the time of the plan: by public transport now, then on foot" do
    finder, requests = finder("WALK" => route(1500))

    found = finder.find(leg("transit", departure: 2.days.from_now))
    assert_equal "walk", found["mode"]
    assert_equal 1500, found["seconds"]
    assert_equal %w[TRANSIT TRANSIT WALK], requests.map { |r| r[:travelMode] }
    assert_nil requests.second[:departureTime]
  end

  test "a past time is not sent: Google would refuse it" do
    finder, requests = finder("TRANSIT" => route(900, %w[TRAM T1]))
    assert_equal ["Tram T1"], finder.find(leg("transit", departure: 1.day.ago))["lines"]
    assert_nil requests.first[:departureTime]
  end

  test "a transit route made only of walking is on foot" do
    finder, = finder("TRANSIT" => route(600))
    assert_equal "walk", finder.find(leg("transit"))["mode"]
  end

  test "Google unreachable or no key: no route, nothing raised" do
    finder, = finder("WALK" => RuntimeError.new("HTTP 403"))
    assert_equal({}, finder.call([leg("walk")]))
    assert_equal({}, RouteFinder.new(api_key: nil).call([leg("walk")]))
  end
end
