require "test_helper"

class ResultPlanBuilderTest < ActiveSupport::TestCase
  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    @tom = User.create!(username: "Tom", email: "tom@test.io", password: "secret123")
    @zoe = User.create!(username: "Zoe", email: "zoe@test.io", password: "secret123")
    # Saturday 13 Nov 2027, 00:00 (no time chosen) → Sunday 14 Nov 2027, 00:00
    @event = @lea.events.create!(destination: "London", category: "trip",
                                 time_from: Time.zone.local(2027, 11, 13), time_to: Time.zone.local(2027, 11, 14))
    [@tom, @zoe].each { |u| @event.invitations.create!(user: u, status: "accepted") }
  end

  def place(name, kind, *ratings)
    s = @event.suggestions.create!(name: name, kind: kind)
    ratings.zip([@lea, @tom, @zoe]).each { |stars, user| s.votes.create!(user: user, rating: stars) }
    s
  end

  def plan = ResultPlanBuilder.new(@event.reload)

  def names(steps) = steps.map { |s| s.suggestion.name }

  test "ranks by total stars, then average, then number of voters, with ties" do
    place("Many", "eat", 4, 4)  # 8 pts, avg 4
    place("High", "eat", 5)     # 5 pts
    place("Mixed", "eat", 5, 3) # 8 pts, avg 4 → tied with Many

    ranked = plan.ranked
    assert_equal %w[Many Mixed High], ranked.map { |r| r.suggestion.name }
    assert_equal [1, 1, 3], ranked.map(&:rank)
    assert_equal [true, true, false], ranked.map(&:tied)
  end

  test "fills each day's slots with the best places, day after day" do
    place("Museum", "activity", 5)
    place("Park", "activity", 4)
    place("Market", "activity", 3)
    place("Pizza", "eat", 5)
    place("Tacos", "eat", 4)
    place("Ramen", "eat", 3)

    days = plan.days
    assert_equal [Date.new(2027, 11, 13), Date.new(2027, 11, 14)], days.map(&:date)
    assert_equal %w[Museum Pizza Park Tacos], names(days[0].steps)
    assert_equal %w[10:00 12:30 15:00 20:00], days[0].steps.map { |s| s.starts_at.strftime("%H:%M") }
    assert_equal %w[Morning Lunch Afternoon Dinner], days[0].steps.map { |s| s.slot[:label] }
    assert_equal %w[Market Ramen], names(days[1].steps)
    assert_equal [1, 2, 3, 4, 5, 6], days.flat_map(&:steps).map(&:number)
  end

  test "only uses the slots of the kinds the organizer wants" do
    @event.update!(kinds: %w[eat])
    place("Pizza", "eat", 5)
    place("Tacos", "eat", 4)

    days = plan.days
    assert_equal %w[Lunch Dinner], days[0].steps.map { |s| s.slot[:label] }
    assert_equal %w[Pizza Tacos], names(days[0].steps)
  end

  test "respects the arrival and return times" do
    @event.update!(time_from: Time.zone.local(2027, 11, 13, 12, 37), time_to: Time.zone.local(2027, 11, 14, 14, 0))
    place("Museum", "activity", 5)
    place("Park", "activity", 4)
    place("Pizza", "eat", 5)
    place("Tacos", "eat", 4)

    days = plan.days
    assert_equal %w[Afternoon Dinner], days[0].steps.map { |s| s.slot[:label] } # arrives 12:37
    assert_equal %w[Morning Lunch], days[1].steps.map { |s| s.slot[:label] }    # leaves 14:00
  end

  test "never schedules unrated or disliked places and keeps the rest as leftovers" do
    @event.update!(time_to: Time.zone.local(2027, 11, 13)) # day trip
    place("Disliked", "eat", 2, 1)
    @event.suggestions.create!(name: "Unrated", kind: "eat")
    place("A", "eat", 5)
    place("B", "eat", 5)
    place("C", "eat", 4)

    p = plan
    assert_equal %w[A B], names(p.days.first.steps)
    assert_equal %w[C], p.leftovers.map { |r| r.suggestion.name }
    assert_equal 1, p.unrated_count
    assert_equal 1, p.disliked_count
  end

  test "links walking directions instead of inventing a duration" do
    place("Museum", "activity", 5)
    place("Pizza", "eat", 5)

    day = plan.days.first
    assert_match "travelmode=walking", day.steps.first.travel_url
    assert_match "origin=Museum%2C+London", day.steps.first.travel_url
    assert_nil day.steps.last.travel_url
    assert_match "google.com/maps/dir", day.route_url
  end

  test "the mode of a trip from the AI's words, and the duration Google computed" do
    assert_equal "transit", ResultPlanBuilder.travel_mode("~20 min by metro")
    assert_equal "drive", ResultPlanBuilder.travel_mode("10 min by taxi")
    assert_equal "walk", ResultPlanBuilder.travel_mode("~5 min walk")
    assert_equal "walk", ResultPlanBuilder.travel_mode(nil)
    assert_equal "Metro D → Bus C3 · 18 min", ResultPlanBuilder.travel_text("seconds" => 1070, "lines" => ["Metro D", "Bus C3"])
    assert_equal "1 h 05", ResultPlanBuilder.travel_text("seconds" => 3900, "lines" => [])
  end

  test "the AI plan: the ways to compute, then the routes Google found shown instead of the estimate" do
    museum = place("Museum", "activity", 5)
    pizza = place("Pizza", "eat", 5)
    ghost = place("Ghost", "activity", 5)
    museum.update!(latitude: 51.5, longitude: -0.1)
    pizza.update!(latitude: 51.51, longitude: -0.12)
    ai_plan = { "days" => [{ "date" => "2027-11-13", "steps" => [
      { "suggestion_id" => museum.id, "start" => "10:00", "end" => "12:00", "travel_to_next" => "~20 min by metro" },
      { "suggestion_id" => pizza.id, "start" => "12:30", "end" => "13:30", "travel_to_next" => "~5 min walk" },
      { "suggestion_id" => ghost.id, "start" => "14:00", "end" => "15:00", "travel_to_next" => "" }
    ] }], "left_out" => [] }

    legs = ResultPlanBuilder.new(@event.reload, ai_plan: ai_plan).legs
    assert_equal ["#{museum.id}-#{pizza.id}"], legs.map(&:key), "Ghost is not located"
    assert_equal "transit", legs.first.mode
    assert_equal Time.zone.local(2027, 11, 13, 12), legs.first.departure

    route = { "mode" => "transit", "seconds" => 1080, "lines" => ["Metro D"], "polyline" => "abc" }
    steps = ResultPlanBuilder.new(@event, ai_plan: ai_plan, routes: { legs.first.key => route }).days.first.steps
    assert_equal ["🚇 Metro D · 18 min", "🚶 ~5 min walk"], steps.first(2).map { |s| "#{s.travel_icon} #{s.travel}" }
    assert_match "travelmode=transit", steps.first.travel_url
    assert_match "travelmode=walking", steps.second.travel_url
    assert_nil steps.last.travel
  end

  test "the AI plan: one lunch and one dinner a day, plus one break; a second meal goes back to the places left out" do
    lunch = place("Bistro", "eat", 5)
    second = place("Pizza", "eat", 5)
    cafe = place("Coffee Lab", "eat", 5)
    dinner = place("Brasserie", "eat", 5)
    cafe.update!(label: "Café")
    ai_plan = { "days" => [{ "date" => "2027-11-13", "steps" => [
      { "suggestion_id" => lunch.id, "start" => "12:30", "end" => "13:30" },
      { "suggestion_id" => second.id, "start" => "15:30", "end" => "16:30" },
      { "suggestion_id" => cafe.id, "start" => "16:45", "end" => "17:15" },
      { "suggestion_id" => dinner.id, "start" => "19:30", "end" => "21:00" }
    ] }], "left_out" => [] }

    builder = ResultPlanBuilder.new(@event.reload, ai_plan: ai_plan)
    assert_equal %w[Bistro Coffee\ Lab Brasserie], names(builder.days.first.steps)
    assert_equal [1, 2, 3], builder.days.first.steps.map(&:number)
    left = builder.leftovers.find { |r| r.suggestion == second }
    assert_equal "Already a lunch that day", builder.leftover_reason(left)
  end

  def ai_plan(*steps, left_out: [])
    { "days" => [{ "date" => "2027-11-13", "steps" => steps.map { |id, start, finish|
      { "suggestion_id" => id, "start" => start, "end" => finish } } }], "left_out" => left_out }
  end

  def timeline(builder) = builder.days.first.steps.map { |s| "#{s.starts_at.strftime('%H:%M')}-#{s.ends_at&.strftime('%H:%M')} #{s.suggestion.name}" }

  test "the AI plan: a lunch before 12:00 or a dinner before 19:00 moves, and the next steps after it" do
    museum = place("Museum", "activity", 5)
    lunch = place("Bistro", "eat", 5)
    park = place("Park", "activity", 5)
    dinner = place("Brasserie", "eat", 5)
    plan = ai_plan([museum.id, "09:30", "11:15"], [lunch.id, "11:30", "12:45"], [park.id, "13:00", "14:00"],
                   [dinner.id, "18:00", "19:30"])

    assert_equal ["09:30-11:15 Museum", "12:00-13:15 Bistro", "13:30-14:30 Park", "19:00-20:30 Brasserie"],
                 timeline(ResultPlanBuilder.new(@event.reload, ai_plan: plan))
  end

  test "the AI plan: a missing lunch or dinner gets the nearest unused restaurant, in a free time" do
    museum = place("Museum", "activity", 5)
    park = place("Park", "activity", 5)
    near = place("Near", "eat", 4)
    far = place("Far", "eat", 5)
    museum.update!(latitude: 51.5, longitude: -0.1)
    park.update!(latitude: 51.5, longitude: -0.1)
    near.update!(latitude: 51.501, longitude: -0.1)
    far.update!(latitude: 51.6, longitude: -0.1)
    plan = ai_plan([museum.id, "10:00", "12:30"], [park.id, "14:30", "16:00"], left_out: [{ "suggestion_id" => far.id, "reason" => "" }])

    builder = ResultPlanBuilder.new(@event.reload, ai_plan: plan)
    assert_equal ["10:00-12:30 Museum", "12:45-14:00 Near", "14:30-16:00 Park", "19:00-20:30 Far"], timeline(builder)
    assert_nil builder.days.first.steps.first.estimate, "the way to the next step changed"
    assert_empty builder.leftovers
  end

  test "the AI plan: a place left out without a reason gets one" do
    museum = place("Museum", "activity", 5)
    park = place("Park", "activity", 5)
    builder = ResultPlanBuilder.new(@event.reload, ai_plan: ai_plan([museum.id, "10:00", "12:00"],
                                                                     left_out: [{ "suggestion_id" => park.id, "reason" => " " }]))
    assert_equal "Didn't fit the schedule", builder.leftover_reason(builder.leftovers.first)
  end

  test "the AI plan: an evening out ending after midnight, with no empty day for the night" do
    @event.update!(time_from: Time.zone.local(2027, 11, 13, 19), time_to: Time.zone.local(2027, 11, 14, 1))
    dinner = place("Bistro", "eat", 5)
    party = place("Party", "activity", 5)
    builder = ResultPlanBuilder.new(@event.reload, ai_plan: ai_plan([dinner.id, "19:00", "20:30"], [party.id, "21:00", "01:00"]))

    assert_equal 1, builder.days.size
    assert_equal ["19:00-20:30 Bistro", "21:00-01:00 Party"], timeline(builder)
    assert_equal Time.zone.local(2027, 11, 14, 1), builder.days.first.steps.last.ends_at
  end

  test "ignores ratings from someone who is no longer a member" do
    place("Mezze", "eat", 5, 1) # Lea 5, Tom 1
    @event.invitations.find_by(user: @tom).update!(status: "declined")

    r = plan.ranked.first
    assert_equal [5, 1], [r.points, r.voters]
    assert_equal 1, plan.voters_count
  end
end
