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

  test "ignores ratings from someone who is no longer a member" do
    place("Mezze", "eat", 5, 1) # Lea 5, Tom 1
    @event.invitations.find_by(user: @tom).update!(status: "declined")

    r = plan.ranked.first
    assert_equal [5, 1], [r.points, r.voters]
    assert_equal 1, plan.voters_count
  end
end
