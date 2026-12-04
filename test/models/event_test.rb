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
