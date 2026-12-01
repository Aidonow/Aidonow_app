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
end
