# Builds the "Plan decided!" programme from the group's votes, day by day.
#
#   plan = ResultPlanBuilder.new(event, ai_plan: event.result&.plan)
#   plan.days   # => [Day(date, steps: [Step(suggestion, starts_at, ends_at…)])]
#
# Two ways to build the days:
# - with ai_plan (the answer of TripPlanGenerator): the AI chose the times, durations and order
#   from the usual opening hours it knows. Each step is checked here: a known, liked place,
#   once, on a trip day, within the arrival and departure times. Anything else is dropped.
# - without (the AI failed, or an older plan): the best places fill the slots of a day
#   template (SLOTS) in order. These times are only suggestions.
# There is no routing API: between two places the plan links to the walking directions on Google Maps.
class ResultPlanBuilder
  # Day template, like the prototype (Morning / Lunch / Afternoon / Dinner)
  SLOTS = [
    { key: "morning",   label: "Morning",   hour: 10, min: 0,  kind: "activity" },
    { key: "lunch",     label: "Lunch",     hour: 12, min: 30, kind: "eat" },
    { key: "afternoon", label: "Afternoon", hour: 15, min: 0,  kind: "activity" },
    { key: "dinner",    label: "Dinner",    hour: 20, min: 0,  kind: "eat" }
  ].freeze

  MIN_AVERAGE = 3       # places the group rated below 3★ on average are not scheduled
  MIN_STAY = 1.hour     # a slot must start at least 1 hour before the return time
  MAX_DAYS = 14         # longer trips: only the first 14 days are shown

  # A rated place and its score
  Ranked = Struct.new(:suggestion, :rank, :tied, :points, :average, :voters, keyword_init: true)

  # A place scheduled in a slot of a day
  # slot: only in the day-template plan; ends_at, note, travel: only in the AI plan
  Step = Struct.new(:ranked, :number, :slot, :starts_at, :ends_at, :note, :travel, :travel_url, keyword_init: true) do
    delegate :suggestion, :rank, :tied, :points, :average, :voters, to: :ranked
  end

  Day = Struct.new(:date, :index, :steps, :route_url, keyword_init: true)

  def initialize(event, ai_plan: nil)
    @event = event
    @ai_plan = ai_plan
    @member_ids = event.members.map(&:id)
    @suggestions = event.suggestions.includes(:votes, :event).order(:created_at).to_a
  end

  def members_count = @member_ids.size

  # Members who rated at least one place (submitted or not)
  def voters_count
    (member_votes.map(&:user_id).uniq & @member_ids).size
  end

  def ratings_count = member_votes.size

  def any_rated? = ranked.any?

  # Every rated place, best first.
  # Ranking: most points (sum of the stars), then best average, then most voters.
  # Places equal on all three share the same rank (1, 1, 3…) and are marked tied.
  def ranked
    @ranked ||= Suggestion::KINDS.flat_map { |kind| rank(@suggestions.select { |s| s.kind == kind }) }
  end

  def unrated_count = @suggestions.size - ranked.size

  # Rated, but disliked by the group: never scheduled
  def disliked_count = ranked.count { |r| r.average < MIN_AVERAGE }

  def trip_days_count
    (last_date - first_date).to_i + 1
  end

  def truncated? = trip_days_count > MAX_DAYS

  # Places liked enough to be planned (average of 3★ or more), best first
  def plannable
    ranked.select { |r| r.average >= MIN_AVERAGE && @event.wants?(r.suggestion.kind) }.sort_by(&:rank)
  end

  # True when the days come from the AI plan, not from the day template
  def ai_plan? = @ai_plan.present?

  # Why the AI left a place out ("Closed on Mondays"), if it said so
  def leftover_reason(ranked)
    days
    @leftover_reasons[ranked.suggestion.id]
  end

  # The programme: the best places fill the slots in order, day after day,
  # within the departure and return times. Only the slots of the kinds the
  # organizer wants (Eat and/or Activity) are used.
  def days
    @days ||= ai_plan? ? ai_days : template_days
  end

  # Places the group liked but that didn't fit in the trip's slots
  def leftovers
    days
    @leftovers
  end

  # First line of the text saved in Result#content by the app (not by the AI)
  SNAPSHOT_HEADER = "Plan decided by the group's votes".freeze

  # Plain-text copy of the plan, saved as the event's Result when the vote is over
  def to_text
    lines = ["#{SNAPSHOT_HEADER} — #{@event.destination.presence || @event.title}"]
    days.each do |day|
      lines << "" << day.date.strftime("%A %-d %B")
      next lines << "Free time" if day.steps.empty?

      day.steps.each do |step|
        details = [step.suggestion.label, step.suggestion.price, step.suggestion.area].compact_blank.join(", ")
        time = [step.starts_at, step.ends_at].compact.map { |t| t.strftime("%H:%M") }.join("-")
        lines << "#{time} #{step.slot ? "#{step.slot[:label]}: " : ''}#{step.suggestion.name}" \
                 "#{" (#{details})" if details.present?}"
      end
    end
    lines << "" << "Also liked: #{leftovers.map { |r| r.suggestion.name }.join(', ')}" if leftovers.any?
    lines.join("\n")
  end

  # True when the saved result is this app-made copy, not a text written by the AI
  def self.snapshot?(content) = content.to_s.start_with?(SNAPSHOT_HEADER)

  private

  # The AI plan, checked step by step (see the class comment)
  def ai_days
    by_id = plannable.index_by { |r| r.suggestion.id }
    planned = Array(@ai_plan["days"]).index_by { |d| d["date"] }
    used = Set.new
    number = 0

    days = dates.each_with_index.map do |date, index|
      steps = Array(planned.dig(date.iso8601, "steps")).filter_map do |step|
        place = by_id[step["suggestion_id"]]
        starts_at = clock(date, step["start"])
        next unless place && starts_at && !used.include?(place.suggestion.id)

        ends_at = clock(date, step["end"])
        ends_at = nil if ends_at && ends_at <= starts_at
        next unless fits?(starts_at, ends_at || starts_at + MIN_STAY)

        used << place.suggestion.id
        Step.new(ranked: place, starts_at: starts_at, ends_at: ends_at,
                 note: step["note"].to_s.strip.presence, travel: step["travel_to_next"].to_s.strip.presence)
      end.sort_by(&:starts_at)
      steps.each { |step| step.number = number += 1 }
      steps.last.travel = nil if steps.any?
      day_with_routes(date, index, steps)
    end

    @leftovers = plannable.reject { |r| used.include?(r.suggestion.id) }
    @leftover_reasons = Array(@ai_plan["left_out"]).to_h { |l| [l["suggestion_id"], l["reason"].to_s.strip.presence] }.compact
    days
  end

  # "10:30" on that date, or nil
  def clock(date, text)
    hour, min = text.to_s.match(/\A(\d{1,2}):(\d{2})\z/)&.captures&.map(&:to_i)
    return unless hour && hour < 24 && min < 60

    date.in_time_zone(@event.time_from.time_zone).change(hour: hour, min: min)
  end

  def day_with_routes(date, index, steps)
    steps.each_cons(2) { |from, to| from.travel_url = directions_url([from, to]) }
    Day.new(date: date, index: index, steps: steps, route_url: (directions_url(steps) if steps.size > 1))
  end

  # The day template: the best places fill the slots in order, day after day
  def template_days
    @leftover_reasons = {}
    queues = Suggestion::KINDS.index_with do |kind|
      ranked.select { |r| r.suggestion.kind == kind && r.average >= MIN_AVERAGE }
    end
    number = 0

    dates.each_with_index.map do |date, index|
      steps = SLOTS.filter_map do |slot|
        next unless @event.wants?(slot[:kind])

        starts_at = slot_time(date, slot)
        next unless fits?(starts_at, starts_at + MIN_STAY)
        next unless (place = queues[slot[:kind]].shift)

        Step.new(ranked: place, number: number += 1, slot: slot, starts_at: starts_at)
      end
      day_with_routes(date, index, steps)
    end.tap { @leftovers = queues.values.flatten.sort_by { |r| [r.rank, r.suggestion.kind] } }
  end

  def member_votes
    @member_votes ||= @suggestions.flat_map(&:votes).select { |v| @member_ids.include?(v.user_id) }
  end

  def rank(suggestions)
    scored = suggestions.filter_map do |suggestion|
      ratings = suggestion.votes.select { |v| @member_ids.include?(v.user_id) }.map(&:rating)
      next if ratings.empty?

      Ranked.new(suggestion: suggestion, points: ratings.sum,
                 average: ratings.sum.to_f / ratings.size, voters: ratings.size)
    end

    key = ->(r) { [-r.points, -r.average, -r.voters] }
    scored = scored.each_with_index.sort_by { |r, i| [*key.(r), i] }.map(&:first) # stable

    scored.each_with_index do |r, i|
      previous = scored[i - 1] if i.positive?
      r.rank = previous && key.(previous) == key.(r) ? previous.rank : i + 1
    end
    scored.each { |r| r.tied = scored.count { |other| other.rank == r.rank } > 1 }
  end

  def first_date = @event.time_from.to_date

  def last_date
    @event.time_to.present? ? @event.time_to.to_date : first_date
  end

  def dates = (first_date..last_date).first(MAX_DAYS)

  def slot_time(date, slot)
    date.in_time_zone(@event.time_from.time_zone).change(hour: slot[:hour], min: slot[:min])
  end

  # A time of 00:00 means "no time chosen" in the trip form: the whole day is free
  def time_chosen?(time) = time.present? && time.strftime("%H:%M") != "00:00"

  # Within the arrival and departure times (when they were chosen)
  def fits?(starts_at, ends_at)
    return false if time_chosen?(@event.time_from) && starts_at < @event.time_from
    return false if time_chosen?(@event.time_to) && ends_at > @event.time_to

    true
  end

  # Google Maps computes the real walking route when the link is opened
  def directions_url(steps)
    places = steps.map { |step| place_query(step.suggestion) }
    params = { api: 1, origin: places.first, destination: places.last, travelmode: "walking" }
    params[:waypoints] = places[1..-2].join("|") if places.size > 2
    "https://www.google.com/maps/dir/?#{URI.encode_www_form(params)}"
  end

  def place_query(suggestion)
    [suggestion.name, suggestion.area, @event.destination].compact_blank.join(", ")
  end
end
