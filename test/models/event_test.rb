require "test_helper"

class EventTest < ActiveSupport::TestCase
  test "upcoming? does not crash on an event without dates" do
    assert Event.new.upcoming?
  end

  test "upcoming? compares the end date, or the start date when there is no end" do
    assert Event.new(time_from: 1.day.from_now).upcoming?
    assert_not Event.new(time_from: 2.days.ago).upcoming?
    assert Event.new(time_from: 2.days.ago, time_to: 1.day.from_now).upcoming?
  end

  test "ongoing?: between the start and the end, or until the end of the start day" do
    assert_not Event.new.ongoing?
    assert_not Event.new(time_from: 1.hour.from_now, time_to: 1.day.from_now).ongoing?
    assert Event.new(time_from: 1.hour.ago, time_to: 1.day.from_now).ongoing?
    assert_not Event.new(time_from: 2.days.ago, time_to: 1.hour.ago).ongoing?
    travel_to Time.zone.local(2027, 5, 3, 15) do
      assert Event.new(time_from: Time.zone.local(2027, 5, 3, 10)).ongoing?
      assert_not Event.new(time_from: Time.zone.local(2027, 5, 2, 10)).ongoing?
    end
  end

  test "last_day: an end in the night belongs to the day before, 00:00 means the whole day" do
    from = Time.zone.local(2027, 5, 7, 19)
    assert_equal Date.new(2027, 5, 7), Event.new(time_from: from, time_to: Time.zone.local(2027, 5, 8, 1)).last_day
    assert_equal Date.new(2027, 5, 8), Event.new(time_from: from, time_to: Time.zone.local(2027, 5, 8, 0)).last_day
    assert_equal Date.new(2027, 5, 8), Event.new(time_from: from, time_to: Time.zone.local(2027, 5, 8, 18)).last_day
    assert_equal Date.new(2027, 5, 7), Event.new(time_from: from).last_day
  end

  def new_event(**attrs)
    user = User.create!(username: "Kinds", email: "kinds@test.io", password: "secret123")
    user.events.new(destination: "London", category: "trip", time_from: 1.day.from_now, **attrs)
  end

  test "an event wants to eat and do activities by default" do
    event = new_event
    assert_equal %w[eat activity], event.kinds
    assert event.wants?("eat")
    assert event.wants?("activity")
  end

  test "kinds keep only known values, in order, and need at least one" do
    event = new_event(kinds: ["", "activity", "shopping", "eat"])
    assert event.valid?
    assert_equal %w[eat activity], event.kinds

    event.kinds = [""]
    assert_not event.valid?
    assert_includes event.errors[:kinds], "pick at least one: Eat or Activity"
  end
end
