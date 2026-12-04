# Builds the "Plan decided!" programme from the group's votes, day by day.
#
#   plan = ResultPlanBuilder.new(event)
#   plan.days   # => [Day(date, steps: [Step(suggestion, slot, starts_at…)])]
#
# What is real data and what is not:
# - places, ratings, the trip dates and the departure / return times come from the database;
# - the time of each step is the start of a slot of the app's day template (SLOTS):
#   it is a *suggested* time, never checked against opening hours;
# - there is no routing API yet: between two places the plan only links to the
#   walking directions on Google Maps, it never shows a duration it doesn't know.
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
  Step = Struct.new(:ranked, :number, :slot, :starts_at, :travel_url, keyword_init: true) do
    delegate :suggestion, :rank, :tied, :points, :average, :voters, to: :ranked
  end

  Day = Struct.new(:date, :index, :steps, :route_url, keyword_init: true)

  def initialize(event)
    @event = event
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

  # The programme: the best places fill the slots in order, day after day,
  # within the departure and return times. Only the slots of the kinds the
  # organizer wants (Eat and/or Activity) are used.
  def days
    @days ||= begin
      queues = Suggestion::KINDS.index_with do |kind|
        ranked.select { |r| r.suggestion.kind == kind && r.average >= MIN_AVERAGE }
      end
      number = 0

      dates.each_with_index.map do |date, index|
        steps = SLOTS.filter_map do |slot|
          next unless @event.wants?(slot[:kind])

          starts_at = slot_time(date, slot)
          next unless fits?(starts_at)
          next unless (place = queues[slot[:kind]].shift)

          Step.new(ranked: place, number: number += 1, slot: slot, starts_at: starts_at)
        end
        steps.each_cons(2) { |from, to| from.travel_url = directions_url([from, to]) }

        Day.new(date: date, index: index, steps: steps,
                route_url: (directions_url(steps) if steps.size > 1))
      end.tap { @leftovers = queues.values.flatten.sort_by { |r| [r.rank, r.suggestion.kind] } }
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
        lines << "#{step.starts_at.strftime('%H:%M')} #{step.slot[:label]}: #{step.suggestion.name}" \
                 "#{" (#{details})" if details.present?}"
      end
    end
    lines << "" << "Also liked: #{leftovers.map { |r| r.suggestion.name }.join(', ')}" if leftovers.any?
    lines.join("\n")
  end

  # True when the saved result is this app-made copy, not a text written by the AI
  def self.snapshot?(content) = content.to_s.start_with?(SNAPSHOT_HEADER)

  private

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

  def fits?(starts_at)
    return false if time_chosen?(@event.time_from) && starts_at < @event.time_from
    return false if time_chosen?(@event.time_to) && starts_at + MIN_STAY > @event.time_to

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
