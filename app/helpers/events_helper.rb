module EventsHelper
  VOTE_STEPS = ["Profiles", "Launch", "AI suggests", "Vote", "Event plan"].freeze

  # Index of the step the trip is at (0..4), like a delivery tracker.
  # 4 lasts until the plan is saved (the AI is building it); 5 means every step is done.
  def vote_step(event)
    if !event.vote_launched?
      event.all_profiles_shared? ? 1 : 0
    elsif !event.suggestions_ready?
      2
    elsif event.vote_open?
      3
    elsif !event.plan_ready?
      4
    else
      5
    end
  end
end
