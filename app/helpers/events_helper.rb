module EventsHelper
  # The trip's steps, shared by the event tracker and the home card: [while it runs, once it's done]
  VOTE_STEPS = [
    ["Sharing profile", "All profiles shared"],
    ["AI finding",      "AI's suggestions"],
    ["Voting",          "Voted"],
    ["Preparing plan",  "Plan decided"]
  ].freeze
  STEP_KEYS = %w[profiles ai votes plan].freeze # css modifier of each step

  # Where the trip is (0..5), like a delivery tracker:
  # 0 profiles being shared, 1 all shared (the organizer launches the vote), 2 the AI suggests,
  # 3 vote open, 4 the AI builds the plan (until it is saved), 5 every step is done.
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

  # The 4 tracker steps: [{ label:, state: "done" | "active" | "todo", key: }]
  # Between two steps (all profiles shared, vote not launched yet) none is active.
  def tracker_steps(event)
    phase = vote_step(event)
    done = [0, 1, 1, 2, 3, 4][phase]
    active = { 0 => 0, 2 => 1, 3 => 2, 4 => 3 }[phase]
    VOTE_STEPS.each_with_index.map do |(running, finished), i|
      state = i < done ? "done" : (i == active ? "active" : "todo")
      { label: state == "done" ? finished : running, state: state, key: STEP_KEYS[i] }
    end
  end

  # Number of places in the decided plan (the boarding pass of the tracker)
  def plan_places_count(event)
    return 0 unless event.result

    ResultPlanBuilder.new(event, ai_plan: event.result.plan).days.sum { |day| day.steps.size }
  end

  # Home card: "Happening now" during the trip, else the text of the step in progress,
  # otherwise of the last one done. [label, css modifier]
  def card_status(event)
    return ["Happening now", "now"] if event.ongoing?

    steps = tracker_steps(event)
    step = steps.find { |s| s[:state] == "active" } || steps.reverse.find { |s| s[:state] == "done" } || steps.first
    key = step[:state] == "done" && step[:key] == "plan" ? "done" : step[:key]
    [step[:label], key]
  end
end
