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

puts "#{Event.count} trips, #{Invitation.count} invitations."
puts "Log in with any of them, e.g. lea@aidonow.test / #{PASSWORD}"
