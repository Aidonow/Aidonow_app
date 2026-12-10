require "test_helper"

class TripPlanGeneratorTest < ActiveSupport::TestCase
  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @tom = User.create!(username: "Tom", email: "tom@test.io", password: "secret123")
    # Sunday 14 Nov 2027 09:00 → Monday 15 Nov 2027 18:00
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: Time.zone.local(2027, 11, 14, 9), time_to: Time.zone.local(2027, 11, 15, 18))
    @event.invitations.create!(user: @tom, status: "accepted")
    @event.preferences.create!(user: @tom, constraints: %w[dog])
    @tate = @event.suggestions.create!(name: "Tate Modern", kind: "activity", label: "Museum", price: "Free", area: "Bankside")
    @tate.votes.create!(user: @tom, rating: 5)
    @tate.votes.create!(user: @lea, rating: 4)
    @places = ResultPlanBuilder.new(@event).plannable
  end

  def generator(client = FakeOpenAIClient.new(answer: { days: [], left_out: [] }))
    TripPlanGenerator.new(@event, places: @places, client: client)
  end

  test "the prompt has the trip window with weekdays, the group and the voted places by id" do
    prompt = generator.prompt
    assert_includes prompt, "Arrival: Sunday 14 November 2027, 09:00"
    assert_includes prompt, "Departure: Monday 15 November 2027, 18:00"
    assert_includes prompt, "Trip days: Sunday 2027-11-14, Monday 2027-11-15"
    assert_includes prompt, "Group: 2 people; constraints for every place: Bringing my dog"
    assert_includes prompt, "id #{@tate.id} | activity | Tate Modern | Museum | Free | Bankside | 4.5★ from 2 votes"
  end

  test "a trip without times leaves the whole days free" do
    @event.update!(time_from: Time.zone.local(2027, 11, 14), time_to: Time.zone.local(2027, 11, 15))
    assert_includes generator.prompt, "Arrival: Sunday 14 November 2027, no time given (morning)"
    assert_includes generator.prompt, "Departure: Monday 15 November 2027, no time given (evening)"
  end

  test "the rules: places by id only, trip window, usual hours, meals, zones, one id once" do
    rules = TripPlanGenerator::SYSTEM_PROMPT
    assert_match(/Use only the supplied place IDs, each at most once/, rules)
    assert_match(/Every ID appears exactly once/, rules)
    assert_match(/Never exclude a place because of a group constraint/, rules)
    assert_match(/trip window > meals > balanced days > route > number of places/, rules)
    assert_match(/Nothing starts before arrival; everything ends by departure/, rules)
    assert_match(/A short outing uses only its window/, rules)
    assert_match(/never before 12:00/, rules)
    assert_match(/never before 19:00/, rules)
    assert_match(/One zone per day, or neighbouring zones/, rules)
    assert_match(/Never state opening hours, closing days or admission times/, rules)
  end

  test "the rules: visits spread evenly over the days, no empty afternoon, at most three a day" do
    rules = TripPlanGenerator::SYSTEM_PROMPT
    assert_match(/full days differ by at most one visit/, rules)
    assert_match(/no gap over 2.5 hours between two steps, the break before dinner included/, rules)
    assert_match(/At most three visits per day besides the meals/, rules)
    assert_match(/Visits happen before dinner/, rules)
    assert_match(/Fill the free hours of partial days too/, rules)
    assert_match(/only when no day has room left/, rules)
    assert_match(/A day is full when the group is there from 11:00 or earlier until 21:00 or later/, rules)
    assert_match(/visits spread evenly, no gap over 2.5 hours on full days/, rules)
    assert_match(/Start the first visit within 1 hour of arrival/, rules)
  end

  test "the places close to each other are grouped in zones, with the nearest zones" do
    @tate.update!(latitude: 51.5076, longitude: -0.0994)
    globe = @event.suggestions.create!(name: "Shakespeare's Globe", kind: "activity", area: "Bankside",
                                       latitude: 51.5081, longitude: -0.0972)
    eye = @event.suggestions.create!(name: "London Eye", kind: "activity", area: "South Bank",
                                     latitude: 51.5033, longitude: -0.1196)
    [globe, eye].each { |s| s.votes.create!(user: @tom, rating: 4) }
    prompt = TripPlanGenerator.new(@event, places: ResultPlanBuilder.new(@event.reload).plannable,
                                           client: FakeOpenAIClient.new(answer: {})).prompt

    assert_includes prompt, "| Bankside | 4.5★ from 2 votes | zone A | 51.5076,-0.0994"
    assert_includes prompt, "Zone A (Bankside): ids #{@tate.id}, #{globe.id} | nearest: B 1.5 km"
    assert_includes prompt, "Zone B (South Bank): ids #{eye.id} | nearest: A 1.5 km"
  end

  test "places Google couldn't locate: no zone, the AI uses their area" do
    assert_includes generator.prompt, "| Bankside | 4.5★ from 2 votes | no zone"
    assert_includes generator.prompt, "Zones: unknown, use the areas"
  end

  test "sends a strict schema and returns the plan" do
    client = FakeOpenAIClient.new(answer: { days: [{ date: "2027-11-14", steps: [] }], left_out: [] })
    assert_equal [{ "date" => "2027-11-14", "steps" => [] }], generator(client).call["days"]
    assert client.last_request.dig(:response_format, :json_schema, :strict)
    assert_equal "trip_plan", client.last_request.dig(:response_format, :json_schema, :name)
  end

  test "a refusal or a cut-off answer raises" do
    assert_raises(TripPlanGenerator::Error) { generator(FakeOpenAIClient.new(refusal: "no")).call }
    assert_raises(TripPlanGenerator::Error) { generator(FakeOpenAIClient.new(answer: {}, finish_reason: :length)).call }
  end
end
