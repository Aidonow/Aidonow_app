# Once the vote is closed: asks the AI for the day-by-day plan (usually 20-40 s), saves it as the
# event's Result, then refreshes the open pages. If the AI fails, the plan of the day template is saved
# instead, so the result page never stays empty. The real ways between the places (RouteFinder) are
# computed then, once, and saved with the plan.
class GenerateTripPlanJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError # the event was deleted

  # Swappable in tests: GenerateTripPlanJob.route_finder_builder = -> { FakeRouteFinder.new }
  class_attribute :route_finder_builder, default: -> { RouteFinder.new }

  def perform(event)
    return if event.result

    builder = ResultPlanBuilder.new(event)
    places = builder.plannable
    ai_plan = places.any? ? ask_ai(event, places) : nil
    plan = ai_plan ? ResultPlanBuilder.new(event, ai_plan: ai_plan) : builder
    event.create_result!(content: plan.to_text, plan: ai_plan, routes: routes(event, plan))
    Notification.notify(event, "plan_ready", to: event.members)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    nil # saved meanwhile
  ensure
    event.update_column(:plan_status, "done")
    event.refresh_pages
  end

  private

  # nil when Google is not reachable: the map then joins the places with straight lines
  def routes(event, plan)
    self.class.route_finder_builder.call.call(plan.legs).presence
  rescue StandardError => e
    Rails.logger.error("[GenerateTripPlanJob] routes of event #{event.id}: #{e.class}: #{e.message}")
    nil
  end

  def ask_ai(event, places)
    TripPlanGenerator.new(event, places: places).call
  rescue StandardError => e
    Rails.logger.error("[GenerateTripPlanJob] event #{event.id}: #{e.class}: #{e.message}")
    nil
  end
end
