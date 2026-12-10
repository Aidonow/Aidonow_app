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
# Between two places: the real way Google computed when the plan was decided (routes, see RouteFinder),
# in the mode the AI wrote ("~20 min by metro"), and a link to the same directions on Google Maps.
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
  DINNER_FROM = 17      # a meal starting from 17:00 is a dinner, before it is a lunch
  # Meal times the AI plan must keep (see #meals_on_time and #add_missing_meals): start window and length
  MEALS = {
    lunch:  { from: "12:00", last: "14:00", length: 75.minutes },
    dinner: { from: "19:00", last: "21:30", length: 90.minutes }
  }.freeze
  GAP = 15.minutes      # at least, between a meal the app moves or adds and the steps around it
  # A café, bar or snack is a break, not a meal: one of them is allowed besides lunch and dinner
  BREAK_WORDS = /caf[eé]|coffee|tea\b|bakery|boulangerie|p[aâ]tisserie|pastry|ice cream|gelato|glace|dessert|snack|bar\b|pub\b|wine|cocktail|cr[eê]pe|brunch/i

  # A rated place and its score
  Ranked = Struct.new(:suggestion, :rank, :tied, :points, :average, :voters, keyword_init: true)

  # A place scheduled in a slot of a day
  # slot: only in the day-template plan; ends_at, note, estimate: only in the AI plan
  # estimate: the travel to the next place as the AI wrote it ("~20 min by metro")
  # route: the way Google computed (RouteFinder), travel: what is shown ("Metro D · 18 min", else the estimate)
  Step = Struct.new(:ranked, :number, :slot, :starts_at, :ends_at, :note, :estimate, :route,
                    :travel, :travel_mode, :travel_url, keyword_init: true) do
    delegate :suggestion, :rank, :tied, :points, :average, :voters, to: :ranked

    def travel_icon = TRAVEL_ICONS.fetch(travel_mode, TRAVEL_ICONS["walk"])
  end

  # The mode of a trip from the AI's words: by public transport, by car, else on foot
  TRAVEL_MODES = { "transit" => /metro|subway|tube|transit|bus|train|tram|rer/i, "drive" => /taxi|car|drive|uber/i }.freeze
  TRAVEL_ICONS = { "walk" => "🚶", "transit" => "🚇", "drive" => "🚕" }.freeze
  MAPS_MODES = { "walk" => "walking", "transit" => "transit", "drive" => "driving" }.freeze

  def self.travel_mode(text)
    TRAVEL_MODES.find { |_, words| text.to_s.match?(words) }&.first || "walk"
  end

  # "Metro D · 18 min", "12 min", "1 h 05"
  def self.travel_text(route)
    minutes = [(route["seconds"].to_i / 60.0).round, 1].max
    duration = minutes < 60 ? "#{minutes} min" : format("%d h %02d", minutes / 60, minutes % 60)
    [Array(route["lines"]).join(" → ").presence, duration].compact.join(" · ")
  end

  Day = Struct.new(:date, :index, :steps, :route_url, keyword_init: true)

  # routes: Result#routes, { "<from id>-<to id>" => route } (see RouteFinder)
  def initialize(event, ai_plan: nil, routes: nil)
    @event = event
    @ai_plan = ai_plan
    @routes = routes || {}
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
    @leftover_reasons[ranked.suggestion.id] || ("Didn't fit the schedule" if ai_plan?)
  end

  # The programme: the best places fill the slots in order, day after day,
  # within the departure and return times. Only the slots of the kinds the
  # organizer wants (Eat and/or Activity) are used.
  def days
    @days ||= ai_plan? ? ai_days : template_days
  end

  # The ways to compute between the places of each day, both located (for RouteFinder)
  def legs
    days.flat_map do |day|
      day.steps.each_cons(2).filter_map do |from, to|
        a, b = from.suggestion, to.suggestion
        next unless a.latitude && b.latitude

        RouteFinder::Leg.new(key: route_key(from, to), mode: self.class.travel_mode(from.estimate),
                             from: { latitude: a.latitude, longitude: a.longitude },
                             to: { latitude: b.latitude, longitude: b.longitude },
                             departure: from.ends_at || to.starts_at)
      end
    end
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
    dropped = {}

    # 1. The AI's steps, checked: known liked places, once, within the trip, one meal of each kind a day
    schedule = dates.map do |date|
      steps = Array(planned.dig(date.iso8601, "steps")).filter_map do |step|
        place = by_id[step["suggestion_id"]]
        starts_at = clock(date, step["start"])
        next unless place && starts_at && !used.include?(place.suggestion.id)

        ends_at = clock(date, step["end"])
        ends_at = after_midnight(ends_at) if ends_at && ends_at <= starts_at
        next unless fits?(starts_at, ends_at || starts_at + MIN_STAY)

        used << place.suggestion.id
        Step.new(ranked: place, starts_at: starts_at, ends_at: ends_at,
                 note: step["note"].to_s.strip.presence, estimate: step["travel_to_next"].to_s.strip.presence)
      end.sort_by(&:starts_at)
      one_meal_each(steps, used, dropped)
    end

    # 2. Meals at the local times, 3. a lunch and a dinner wherever an unused restaurant can fill them
    schedule = schedule.map { |steps| meals_on_time(steps, used, dropped) }
    spare = plannable.select { |r| r.suggestion.kind == "eat" && !break?(r.suggestion) && !used.include?(r.suggestion.id) }
    schedule = dates.zip(schedule).map { |date, steps| add_missing_meals(date, steps, spare, used, dropped) }

    number = 0
    days = dates.each_with_index.map do |date, index|
      steps = schedule[index]
      steps.each { |step| step.number = number += 1 }
      steps.last.estimate = nil if steps.any?
      day_with_routes(date, index, steps)
    end

    @leftovers = plannable.reject { |r| used.include?(r.suggestion.id) }
    @leftover_reasons = Array(@ai_plan["left_out"]).to_h { |l| [l["suggestion_id"], l["reason"].to_s.strip.presence] }
                                                   .compact.merge(dropped)
    days
  end

  def break?(suggestion) = suggestion.label.to_s.match?(BREAK_WORDS)

  def meal_of(step)
    return unless step.suggestion.kind == "eat"

    if break?(step.suggestion) then :break
    elsif step.starts_at.hour >= DINNER_FROM then :dinner
    else :lunch
    end
  end

  def end_of(step) = step.ends_at || step.starts_at + MIN_STAY

  # A lunch before 12:00 or a dinner before 19:00 (the AI sometimes does it) moves to that time, and the
  # next steps move as much as needed, keeping their duration and the time the AI left between them.
  # A step pushed past the departure goes back to the places left out.
  def meals_on_time(steps, used, dropped)
    previous_end = previous_planned_end = nil
    steps.filter_map do |step|
      planned_start = step.starts_at
      earliest = [planned_start]
      earliest << clock(step.starts_at.to_date, MEALS[meal_of(step)][:from]) if meal_of(step).in?(%i[lunch dinner])
      earliest << previous_end + [planned_start - previous_planned_end, 0].max if previous_end
      starts_at = earliest.max
      previous_planned_end = end_of(step)

      if starts_at != planned_start
        length = step.ends_at && step.ends_at - step.starts_at
        step.starts_at = starts_at
        step.ends_at = starts_at + length if length
        unless fits?(step.starts_at, end_of(step))
          used.delete(step.suggestion.id)
          dropped[step.suggestion.id] = "No time left that day"
          next
        end
      end
      previous_end = end_of(step)
      step
    end
  end

  # A day with steps but no lunch or dinner gets the nearest unused restaurant, in the first free time
  # of that meal, when there is one: the AI sometimes leaves a meal empty while a voted restaurant is free.
  def add_missing_meals(date, steps, spare, used, dropped)
    return steps if steps.empty?

    MEALS.each_key do |meal|
      next if steps.any? { |step| meal_of(step) == meal }

      starts_at = free_time(date, steps, meal) or next
      restaurant = nearest(spare, steps, starts_at) or next

      spare.delete(restaurant)
      used << restaurant.suggestion.id
      dropped.delete(restaurant.suggestion.id)
      before = steps.reverse.find { |step| step.starts_at < starts_at }
      before&.estimate = nil # it was the way to the next step: Google computes the new one
      steps = (steps + [Step.new(ranked: restaurant, starts_at: starts_at, ends_at: starts_at + MEALS[meal][:length])])
              .sort_by(&:starts_at)
    end
    steps
  end

  # The first start, on the quarter hour, in the meal's window, with GAP around it and within the trip
  def free_time(date, steps, meal)
    window = MEALS[meal]
    from = clock(date, window[:from])
    last = clock(date, window[:last])
    candidates = [from] + steps.map { |step| quarter(end_of(step) + GAP) }
    candidates.select { |time| time.between?(from, last) }.sort.find do |time|
      finish = time + window[:length]
      fits?(time, finish) && steps.none? { |step| time < end_of(step) + GAP && finish + GAP > step.starts_at }
    end
  end

  def quarter(time)
    time = time.change(sec: 0)
    time.min % 15 == 0 ? time : time + (15 - time.min % 15).minutes
  end

  # The unused restaurant closest to the steps just before and after that time, then the best rated
  def nearest(spare, steps, time)
    around = [steps.reverse.find { |step| step.starts_at < time }, steps.find { |step| step.starts_at > time }]
             .compact.map(&:suggestion).select(&:latitude)
    spare.min_by do |r|
      place = r.suggestion
      km = place.latitude && around.any? ? around.map { |other| PlaceZones.km(other, place) }.min : Float::INFINITY
      [km, r.rank]
    end
  end

  # At most one lunch and one dinner a day, plus one break (café, bar, snack): the AI sometimes adds
  # a second restaurant to place a liked one. The later one goes back to the places left out.
  def one_meal_each(steps, used, dropped)
    seen = Set.new
    steps.reject do |step|
      suggestion = step.suggestion
      next false unless suggestion.kind == "eat"

      meal = meal_of(step)
      next false if seen.add?(meal) # the first of the day stays

      used.delete(suggestion.id)
      dropped[suggestion.id] = meal == :break ? "One break a day" : "Already a #{meal} that day"
      true
    end
  end

  # "10:30" on that date, or nil
  def clock(date, text)
    hour, min = text.to_s.match(/\A(\d{1,2}):(\d{2})\z/)&.captures&.map(&:to_i)
    return unless hour && hour < 24 && min < 60

    date.in_time_zone(@event.time_from.time_zone).change(hour: hour, min: min)
  end

  def day_with_routes(date, index, steps)
    steps.each_cons(2) do |from, to|
      from.route = @routes[route_key(from, to)]
      from.travel_mode = from.route&.dig("mode") || self.class.travel_mode(from.estimate)
      from.travel = from.route ? self.class.travel_text(from.route) : from.estimate
      from.travel_url = directions_url([from, to], mode: from.travel_mode)
    end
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

  def last_date = @event.last_day

  def dates = (first_date..last_date).first(MAX_DAYS)

  def slot_time(date, slot)
    date.in_time_zone(@event.time_from.time_zone).change(hour: slot[:hour], min: slot[:min])
  end

  # A time of 00:00 means "no time chosen" in the trip form: the whole day is free
  def time_chosen?(time) = time.present? && time.strftime("%H:%M") != "00:00"

  # An end before the start: the next morning when it is a late night ("19:00"-"01:00"), else no end
  def after_midnight(ends_at)
    ends_at + 1.day if ends_at.hour < Event::OVERNIGHT_UNTIL
  end

  # Within the arrival and departure times (when they were chosen)
  def fits?(starts_at, ends_at)
    return false if time_chosen?(@event.time_from) && starts_at < @event.time_from
    return false if time_chosen?(@event.time_to) && ends_at > @event.time_to

    true
  end

  def route_key(from, to) = "#{from.suggestion.id}-#{to.suggestion.id}"

  # Google Maps computes the route again when the link is opened (the whole day: on foot)
  def directions_url(steps, mode: "walk")
    places = steps.map { |step| place_query(step.suggestion) }
    params = { api: 1, origin: places.first, destination: places.last, travelmode: MAPS_MODES.fetch(mode) }
    params[:waypoints] = places[1..-2].join("|") if places.size > 2
    "https://www.google.com/maps/dir/?#{URI.encode_www_form(params)}"
  end

  def place_query(suggestion)
    [suggestion.name, suggestion.area, @event.destination].compact_blank.join(", ")
  end
end
