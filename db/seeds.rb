# Demo data: friends to invite + a few trips.
# Idempotent: run `bin/rails db:seed` as often as you like.
# Every seeded account uses the password "password".

if Rails.env.production?
  puts "Skipping demo seeds in production."
  return
end

PASSWORD = "password"
FRIENDS = %w[lea hugo mei tom awa karim ines].freeze

users = FRIENDS.index_with do |name|
  User.find_or_create_by!(email: "#{name}@aidonow.test") do |u|
    u.username = name.capitalize
    u.password = PASSWORD
  end
end
puts "#{users.size} friends: #{users.values.map(&:email).join(', ')}"

def seed_trip(organizer, destination:, from:, to:, guests:, title: nil)
  # Event defaults a blank title to the destination, so look it up the same way
  event = organizer.events.find_or_create_by!(destination: destination, title: title.presence || destination) do |e|
    e.category = "trip"
    e.kinds = Event::KINDS.keys
    e.time_from = from
    e.time_to = to
  end
  guests.each do |user, status|
    event.invitations.find_or_create_by!(user: user) { |i| i.status = status }
  end
  event
end

lea, hugo, mei, tom, awa, karim, ines = users.values_at(*FRIENDS)

seed_trip(lea, destination: "London", title: "London weekend",
          from: 2.weeks.from_now.beginning_of_week(:saturday).change(hour: 10),
          to: 2.weeks.from_now.beginning_of_week(:saturday).advance(days: 1).change(hour: 18),
          guests: { hugo => "accepted", mei => "accepted", tom => "pending", awa => "pending" })

seed_trip(lea, destination: "Lisbon",
          from: 3.months.ago.change(hour: 9), to: (3.months.ago + 1.day).change(hour: 20),
          guests: { hugo => "accepted", mei => "accepted", awa => "accepted" })

seed_trip(hugo, destination: "Amsterdam",
          from: 6.weeks.ago.change(hour: 8), to: (6.weeks.ago + 1.day).change(hour: 19),
          guests: { lea => "accepted", tom => "accepted", ines => "accepted", karim => "declined" })

seed_trip(karim, destination: "Marseille", title: "Calanques day",
          from: 1.month.from_now.change(hour: 9), to: 1.month.from_now.change(hour: 21),
          guests: { lea => "pending", ines => "accepted" })

# Paris, in the demo account: Eve, Jean and Elyas have all joined and shared
# their profile, so the demo user (organizer) can ask the AI for suggestions right away.
demo = User.find_or_create_by!(email: "demo@example.com") { |u| u.username = "Demo"; u.password = PASSWORD }
eve, jean, elyas = %w[eve jean elyas].map do |name|
  User.find_or_create_by!(email: "#{name}@aidonow.test") { |u| u.username = name.capitalize; u.password = PASSWORD }
end
paris = seed_trip(demo, destination: "Paris, France", title: "Paris weekend",
                  from: 3.weeks.from_now.beginning_of_week(:saturday).change(hour: 10),
                  to: 3.weeks.from_now.beginning_of_week(:saturday).advance(days: 1).change(hour: 19),
                  guests: { eve => "accepted", jean => "accepted", elyas => "accepted" })
{
  demo  => { interests: %w[culture foodie], budgets: "$$", constraints: [],
             foods: { "french" => "like", "streetfood" => "like", "fastfood" => "like" },
             notes: "A classic Parisian brasserie and a walk along the Seine at sunset." },
  eve   => { interests: %w[culture terrace], budgets: "$$", constraints: [],
             foods: { "french" => "like", "italian" => "like", "seafood" => "like" },
             notes: "I'd love one big museum and a sunny terrace for lunch.",
             message: "So happy we're doing this!" },
  jean  => { interests: %w[foodie nightlife], budgets: "$$$", constraints: [],
             foods: { "traditional" => "like", "japanese" => "like", "fastfood" => "like" },
             notes: "A real bistro with steak frites, and a cocktail bar in the evening.",
             message: "I'm in charge of the wine 🍷" },
  elyas => { interests: %w[nature shopping], budgets: "$", constraints: %w[dog],
             foods: { "vegetarian" => "like", "lebanese" => "like", "steakhouse" => "like" },
             notes: "I'm vegetarian and bringing my dog, so places where dogs are welcome please.",
             message: "Arriving Saturday morning by train." }
}.each do |user, prefs|
  paris.preferences.find_or_initialize_by(user: user).update!(prefs)
end
puts "Paris weekend: demo@example.com (organizer), Eve, Jean and Elyas, all profiles shared."

# One trip per tracker step, in the demo account (demo organizer, Eve, Jean and Elyas invited).
# States are set with update_columns: no job, no OpenAI call. The "generating" trips stay frozen on their step
# for Event::AI_STALE_AFTER (5 min) after each db:seed; then they show the AI as failed (Barcelona) or restart it (Vienna).
STEP_PREFS = {
  demo  => { interests: %w[culture foodie], budgets: "$$", foods: { "french" => "like" } },
  eve   => { interests: %w[culture terrace], budgets: "$$", foods: { "italian" => "like" } },
  jean  => { interests: %w[foodie nightlife], budgets: "$$$", foods: { "japanese" => "like" } },
  elyas => { interests: %w[nature shopping], budgets: "$", constraints: %w[dog], foods: { "vegetarian" => "like" } }
}.freeze
STEP_PLACES = [
  { name: "Trattoria da Enzo", kind: "eat", emoji: "🍝", label: "Italian", price: "$$", area: "Old town",
    content: "📍 Near the main square\n🍷 Matches foodie" },
  { name: "Green Bowl", kind: "eat", emoji: "🥗", label: "Vegetarian", price: "$", area: "Centre",
    content: "🌱 Vegetarian menu\n🐶 Dogs welcome" },
  { name: "City Museum", kind: "activity", emoji: "🏛️", label: "Museum", price: "$", area: "Old town",
    content: "🎨 Matches culture" },
  { name: "Riverside Park", kind: "activity", emoji: "🌳", label: "Park", price: "Free", area: "Riverside",
    content: "🌿 Matches nature\n🐶 Dogs welcome" }
].freeze

def seed_step_trip(organizer, guests, destination:, step:, weeks:, shared:)
  start = weeks.weeks.from_now.beginning_of_week(:saturday).change(hour: 10)
  event = seed_trip(organizer, destination: destination, title: "#{destination} – #{step}",
                    from: start, to: start.advance(days: 1).change(hour: 19),
                    guests: guests.index_with { "accepted" })
  shared.each { |user| event.preferences.find_or_initialize_by(user: user).update!(STEP_PREFS.fetch(user)) }
  event
end

def seed_places(event, ratings)
  STEP_PLACES.each_with_index do |attrs, i|
    place = event.suggestions.find_or_create_by!(name: attrs[:name]) { |s| s.assign_attributes(attrs) }
    ratings.each { |user, stars| place.votes.find_or_create_by!(user: user) { |v| v.rating = stars[i] } }
  end
end

guests = [eve, jean, elyas]
everyone = [demo, *guests]
ratings = { demo => [5, 3, 4, 4], eve => [4, 2, 5, 3], jean => [5, 4, 3, 2], elyas => [2, 5, 3, 5] }

# 1. Sharing profile: Jean and Elyas haven't shared yet
seed_step_trip(demo, guests, destination: "Rome", step: "Sharing profile", weeks: 4, shared: [demo, eve])

# 2. All profiles shared, the vote isn't launched yet (the "Launch" button shows)
seed_step_trip(demo, guests, destination: "Berlin", step: "Ready to launch", weeks: 5, shared: everyone)

# 3. AI finding: vote launched, the AI is still looking
barcelona = seed_step_trip(demo, guests, destination: "Barcelona", step: "AI finding", weeks: 6, shared: everyone)
barcelona.update_columns(vote_deadline: 2.days.from_now, suggestions_status: "generating", suggestions_started_at: Time.current)

# 4. Voting: open for 2 more days, Eve and Jean have already voted
prague = seed_step_trip(demo, guests, destination: "Prague", step: "Voting", weeks: 7, shared: everyone)
prague.update_columns(vote_deadline: 2.days.from_now, suggestions_status: "ready")
seed_places(prague, ratings.slice(eve, jean))
prague.preferences.where(user: [eve, jean]).update_all(voted_at: 1.hour.ago)

# 5. Preparing plan: vote closed with ratings, the AI is building the plan
vienna = seed_step_trip(demo, guests, destination: "Vienna", step: "Preparing plan", weeks: 8, shared: everyone)
vienna.update_columns(vote_deadline: 1.hour.ago, suggestions_status: "ready", plan_status: "generating",
                      plan_started_at: Time.current)
seed_places(vienna, ratings)
vienna.preferences.update_all(voted_at: 2.hours.ago)

# 6. Plan decided: the plan is saved
amsterdam = seed_step_trip(demo, guests, destination: "Amsterdam", step: "Plan decided", weeks: 9, shared: everyone)
amsterdam.update_columns(vote_deadline: 1.day.ago, suggestions_status: "ready", plan_status: "done")
seed_places(amsterdam, ratings)
amsterdam.preferences.update_all(voted_at: 1.day.ago)
amsterdam.result || amsterdam.create_result!(content: <<~PLAN)
  Saturday
  10:00-12:30 City Museum
  13:00-14:15 Lunch: Trattoria da Enzo
  15:00-16:30 Riverside Park
  Sunday
  12:30-13:30 Lunch: Green Bowl
PLAN
puts "Tracker steps (demo@example.com): Rome, Berlin, Barcelona, Prague, Vienna, Amsterdam."

# 7. On the road: Lyon is happening today and tomorrow, with the AI plan saved, to watch the path of the day
# on "Plan decided!" follow the clock. Dates move to today at each db:seed. Simulate a time in development:
# /events/:id/result?now=<today>T12:45
LYON_PLACES = [
  { name: "Basilique Notre-Dame de Fourvière", kind: "activity", emoji: "⛪", label: "Basilica", price: "Free",
    area: "Fourvière", content: "🌄 The best view over Lyon\n🎨 Matches culture" },
  { name: "Daniel et Denise Saint-Jean", kind: "eat", emoji: "🍲", label: "Bouchon lyonnais", price: "$$",
    area: "Vieux Lyon", content: "🥘 Pâté en croûte and quenelles\n🍷 Matches foodie" },
  { name: "Traboules du Vieux Lyon", kind: "activity", emoji: "🚪", label: "Walk", price: "Free",
    area: "Vieux Lyon", content: "🕵️ Hidden Renaissance passages" },
  { name: "Parc de la Tête d'Or", kind: "activity", emoji: "🌳", label: "Park", price: "Free",
    area: "6th arrondissement", content: "🌿 Matches nature\n🐶 Dogs welcome" },
  { name: "Café Comptoir Abel", kind: "eat", emoji: "🍷", label: "Bistro", price: "$$",
    area: "Ainay", content: "🥩 One of the oldest bouchons in Lyon" },
  { name: "Musée des Confluences", kind: "activity", emoji: "🦕", label: "Museum", price: "$",
    area: "Confluence", content: "🔬 Science and anthropology\n🎨 Matches culture" },
  { name: "Les Halles Paul Bocuse", kind: "eat", emoji: "🧀", label: "Food hall", price: "$$",
    area: "Part-Dieu", content: "🦪 Oysters, cheese and pralines\n🌱 Vegetarian stands" }
].freeze
# Where they are, for the map of the plan: no call to Google in the seeds
LYON_POSITIONS = {
  "Basilique Notre-Dame de Fourvière" => [45.7623, 4.8227], "Daniel et Denise Saint-Jean" => [45.7620, 4.8273],
  "Traboules du Vieux Lyon" => [45.7639, 4.8275], "Parc de la Tête d'Or" => [45.7772, 4.8556],
  "Café Comptoir Abel" => [45.7540, 4.8258], "Musée des Confluences" => [45.7326, 4.8181],
  "Les Halles Paul Bocuse" => [45.7629, 4.8506]
}.freeze
# [place, start, end, trip to the next place] — day 1 then day 2
LYON_DAYS = [
  [["Basilique Notre-Dame de Fourvière", "10:00", "11:30", "~15 min walk"],
   ["Daniel et Denise Saint-Jean", "12:00", "13:30", "~5 min walk"],
   ["Traboules du Vieux Lyon", "14:00", "16:00", "~20 min by metro"],
   ["Parc de la Tête d'Or", "16:30", "18:30", "~25 min by metro"],
   ["Café Comptoir Abel", "20:00", "22:00", nil]],
  [["Musée des Confluences", "10:00", "12:30", "~20 min by tram"],
   ["Les Halles Paul Bocuse", "13:00", "14:30", nil]]
].freeze

today = Time.zone.today
lyon = seed_trip(demo, destination: "Lyon", title: "Lyon – On the road",
                 from: today.in_time_zone.change(hour: 9), to: (today + 1).in_time_zone.change(hour: 18),
                 guests: guests.index_with { "accepted" })
# Already seeded on another day: move the trip to today
lyon.update!(time_from: today.in_time_zone.change(hour: 9), time_to: (today + 1).in_time_zone.change(hour: 18))
everyone.each { |user| lyon.preferences.find_or_initialize_by(user: user).update!(STEP_PREFS.fetch(user)) }
lyon.preferences.update_all(voted_at: 2.days.ago)
lyon.update_columns(vote_deadline: 2.days.ago, suggestions_status: "ready", plan_status: "done")

lyon_ids = LYON_PLACES.to_h do |attrs|
  place = lyon.suggestions.find_or_create_by!(name: attrs[:name]) { |s| s.assign_attributes(attrs) }
  latitude, longitude = LYON_POSITIONS.fetch(attrs[:name])
  place.update_columns(latitude: latitude, longitude: longitude)
  everyone.each_with_index { |user, i| place.votes.find_or_create_by!(user: user) { |v| v.rating = [5, 4][i % 2] } }
  [attrs[:name], place.id]
end

lyon_plan = {
  "days" => LYON_DAYS.each_with_index.map do |steps, i|
    { "date" => (today + i).iso8601,
      "steps" => steps.map do |name, start, finish, travel|
        { "suggestion_id" => lyon_ids.fetch(name), "start" => start, "end" => finish, "travel_to_next" => travel }
      end }
  end,
  "left_out" => []
}
(lyon.result || lyon.build_result).update!(content: ResultPlanBuilder.new(lyon, ai_plan: lyon_plan).to_text, plan: lyon_plan)
puts "On the road (demo@example.com): Lyon, today and tomorrow, plan decided."

puts "#{Event.count} trips, #{Invitation.count} invitations."
puts "Log in with any of them, e.g. lea@aidonow.test / #{PASSWORD}"
