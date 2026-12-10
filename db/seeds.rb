# Demo data for the demo at Le Wagon: 4 members and 3 events with their plan decided.
# - Happening now: "Paris Le Wagon", Thu 10 Dec 2026 09:00 → Sat 12 Dec 01:00.
#   Fri 11: the Demo Day at the campus (15:00-18:00), then the batch party at Point Éphémère (19:00-01:00).
# - History: "London – 3 days" (13-15 Nov 2026) and the Aidonow Team's Saturday night out (5 Dec 2026):
#   a dinner near the campus, then a ping-pong bar.
# Then (Google, optional) photos and real routes, with the EVENT_ID the seed prints:
#   bin/rails db:seed && bin/rails suggestions:locate plans:routes EVENT_ID=<ids>
#
# The organizer is Jean; Daniel, Eve and Elyas are invited.
# Development: deletes everything first; Jean is jean@aidonow.test, Daniel daniel@aidonow.me;
# every account uses the password "password".
# Production (Heroku, see docs/heroku-deploy.md): only on purpose, with SEED_DEMO=yes and a
# SEED_PASSWORD. Jean is aido@aido.com: kept as it is when it already exists (name, avatar and
# password too), only its demo events are replaced. The 3 guests (daniel@aidonow.test, eve@…,
# elyas@…) are deleted and created again. Real users and their trips are not touched.

ORGANIZER_EMAIL = Rails.env.production? ? "aido@aido.com" : "jean@aidonow.test"
GUESTS = {
  (Rails.env.production? ? "daniel@aidonow.test" : "daniel@aidonow.me") => { username: "Daniel", avatar: "aido" },
  "eve@aidonow.test"   => { username: "Eve",   avatar: "photo" },
  "elyas@aidonow.test" => { username: "Elyas", avatar: "randonnee" }
}.freeze
TITLES = ["Paris Le Wagon", "London – 3 days", "Aidonow Team – Saturday night"].freeze

if Rails.env.production?
  unless ENV["SEED_DEMO"] == "yes"
    puts "Skipping demo seeds in production (set SEED_DEMO=yes to create the demo events)."
    return
  end
  PASSWORD = ENV["SEED_PASSWORD"].to_s
  abort "SEED_PASSWORD is missing or too short (8 characters at least): the site is public." if PASSWORD.length < 8

  # Only the demo guests, with everything that is theirs (trips, profiles, votes, notifications)
  User.where(email: GUESTS.keys).destroy_all
  organizer = User.find_by(email: ORGANIZER_EMAIL)
  organizer&.events&.where(title: TITLES)&.destroy_all
  organizer ||= User.create!(email: ORGANIZER_EMAIL, password: PASSWORD, username: "Jean", avatar: "cuisine")
  puts "Demo guests and events deleted, other users untouched."
else
  PASSWORD = "password"

  # Delete everything (children first: foreign keys)
  [Notification, Vote, Suggestion, Result, Preference, Invitation, Event, User].each(&:delete_all)
  puts "Database emptied."
  organizer = User.create!(email: ORGANIZER_EMAIL, password: PASSWORD, username: "Jean", avatar: "cuisine")
end

# ---- 4 members, each with an avatar of the app ----
jean = organizer
daniel, eve, elyas = GUESTS.map { |email, attrs| User.create!(email: email, password: PASSWORD, **attrs) }
guests = [daniel, eve, elyas]
everyone = [jean, *guests]

PREFERENCES = {
  jean      => { interests: %w[foodie nightlife], budgets: "$$$", constraints: [],
                 foods: { "traditional" => "like", "steakhouse" => "like" },
                 notes: "A good dinner and a place to go out after.",
                 message: "I'm in charge of the drinks 🍻" },
  daniel    => { interests: %w[culture foodie], budgets: "$$", constraints: [],
                 foods: { "french" => "like", "streetfood" => "like" },
                 notes: "A classic bistro and a walk along the water.",
                 message: "Can't wait for the Demo Day!" },
  eve       => { interests: %w[culture terrace], budgets: "$$", constraints: [],
                 foods: { "french" => "like", "italian" => "like" },
                 notes: "One big museum and a sunny terrace please.",
                 message: "So happy we're doing this!" },
  elyas     => { interests: %w[nature shopping], budgets: "$", constraints: %w[dog],
                 foods: { "vegetarian" => "like", "lebanese" => "like" },
                 notes: "I'm vegetarian and bringing my dog.",
                 message: "See you there!" }
}.freeze

def time_at(date, clock) = Time.zone.parse("#{date} #{clock}")

# An event of the organizer with its 3 guests, everyone's profile, the places the AI suggested,
# everyone's votes and the plan decided.
# places: name => attributes (position: [lat, lng], no call to Google in the seeds)
# days: date => [[place name, start, end, way to the next place]] (an end before the start: after midnight)
def seed_event(organizer, guests, preferences, title:, destination:, category:, from:, to:, places:, days:)
  event = organizer.events.create!(title: title, destination: destination, category: category,
                                   kinds: Event::KINDS.keys, time_from: from, time_to: to)
  guests.each { |user| event.invitations.create!(user: user, status: "accepted") }
  # Vote already closed, so sharing the profiles below sends no "everyone is ready" notification
  event.update_columns(vote_deadline: from - 2.days)
  preferences.each { |user, prefs| event.preferences.create!(user: user, **prefs) }

  members = [organizer, *guests]
  ids = places.each_with_index.to_h do |(name, attrs), i|
    latitude, longitude = attrs[:position]
    place = event.suggestions.create!(name: name, **attrs.except(:position), latitude: latitude, longitude: longitude)
    # 4 or 5 stars each: every place is liked enough to be planned
    members.each_with_index { |user, m| place.votes.create!(user: user, rating: (i + m).even? ? 5 : 4) }
    [name, place.id]
  end

  plan = {
    "days" => days.map do |date, steps|
      { "date" => date.iso8601,
        "steps" => steps.map do |name, start, finish, travel|
          { "suggestion_id" => ids.fetch(name), "start" => start, "end" => finish, "travel_to_next" => travel }
        end }
    end,
    "left_out" => []
  }

  # Everyone voted, the vote is closed, the plan is decided
  event.preferences.update_all(voted_at: from - 2.days)
  event.update_columns(suggestions_status: "ready", plan_status: "done")
  event.create_result!(content: ResultPlanBuilder.new(event, ai_plan: plan).to_text, plan: plan)
  event
end

# ---- Happening now: Paris Le Wagon, Thu 10 Dec 09:00 → Sat 12 Dec 01:00 ----
thursday = Date.new(2026, 12, 10)
friday = thursday + 1
paris = seed_event(
  organizer, guests, PREFERENCES,
  title: "Paris Le Wagon", destination: "Paris, France", category: "trip",
  from: time_at(thursday, "09:00"), to: time_at(friday + 1, "01:00"),
  places: {
    "Musée du Louvre" => { kind: "activity", emoji: "🏛️", label: "Museum", price: "$$", area: "1st arrondissement",
                           content: "🖼️ The Mona Lisa and 35,000 works\n🎨 Matches culture", position: [48.8606, 2.3376] },
    "Bouillon Chartier" => { kind: "eat", emoji: "🍲", label: "Bouillon", price: "$", area: "Grands Boulevards",
                             content: "🕰️ A Parisian canteen since 1896\n💶 Matches every budget", position: [48.8719, 2.3434] },
    "Musée d'Orsay" => { kind: "activity", emoji: "🎨", label: "Museum", price: "$$", area: "Rive Gauche",
                         content: "🌻 Monet, Van Gogh and Renoir\n🎨 Matches culture", position: [48.8600, 2.3266] },
    "Le Relais de l'Entrecôte" => { kind: "eat", emoji: "🥩", label: "Steak frites", price: "$$", area: "Saint-Germain",
                                    content: "🍟 One dish only: steak frites\n🥩 Jean's wish", position: [48.8541, 2.3328] },
    "Sainte-Chapelle" => { kind: "activity", emoji: "⛪", label: "Chapel", price: "$", area: "Île de la Cité",
                           content: "🌈 1,113 stained-glass windows\n🎨 Matches culture", position: [48.8554, 2.3450] },
    "L'As du Fallafel" => { kind: "eat", emoji: "🧆", label: "Falafel", price: "$", area: "Le Marais",
                            content: "🌱 Vegetarian pita, the best in the Marais\n🐶 Takeaway, dog friendly",
                            position: [48.8575, 2.3590] },
    "Musée Carnavalet" => { kind: "activity", emoji: "🏺", label: "Museum", price: "Free", area: "Le Marais",
                            content: "📜 The history of Paris, free entry\n🎨 Matches culture", position: [48.8576, 2.3626] },
    "Campus Le Wagon Paris – Demo Day" => { kind: "activity", emoji: "🚀", label: "Demo Day", price: "Free",
                                            area: "Oberkampf", content: "💻 The final projects of the batch\n🎤 Cheer for the team!",
                                            position: [48.8653, 2.3793] },
    "Batch party – Point Éphémère" => { kind: "activity", emoji: "🎉", label: "Party", price: "$", area: "Canal Saint-Martin",
                                        content: "📍 200 Quai de Valmy, 75010 Paris\n🥂 The batch celebrates!",
                                        position: [48.8817, 2.3685] }
  },
  days: {
    thursday => [["Musée du Louvre", "09:30", "12:30", "~15 min walk"],
                 ["Bouillon Chartier", "12:45", "14:00", "~20 min by metro"],
                 ["Musée d'Orsay", "14:45", "17:30", "~15 min walk"],
                 ["Le Relais de l'Entrecôte", "19:30", "21:00", nil]],
    friday => [["Sainte-Chapelle", "10:00", "11:30", "~20 min walk"],
               ["L'As du Fallafel", "12:00", "13:15", "~5 min walk"],
               ["Musée Carnavalet", "13:30", "14:30", "~20 min by metro"],
               ["Campus Le Wagon Paris – Demo Day", "15:00", "18:00", "~20 min by metro"],
               ["Batch party – Point Éphémère", "19:00", "01:00", nil]]
  }
)

# ---- History: London, Fri 13 → Sun 15 Nov ----
london_day = Date.new(2026, 11, 13)
london = seed_event(
  organizer, guests, PREFERENCES,
  title: "London – 3 days", destination: "London, United Kingdom", category: "trip",
  from: time_at(london_day, "10:00"), to: time_at(london_day + 2, "18:00"),
  places: {
    "British Museum" => { kind: "activity", emoji: "🏛️", label: "Museum", price: "Free", area: "Bloomsbury",
                          content: "🗿 The Rosetta Stone, free entry\n🎨 Matches culture", position: [51.5194, -0.1270] },
    "Dishoom Covent Garden" => { kind: "eat", emoji: "🍛", label: "Indian", price: "$$", area: "Covent Garden",
                                 content: "🫓 Bombay café, famous black daal\n🌱 Vegetarian friendly", position: [51.5124, -0.1269] },
    "National Gallery" => { kind: "activity", emoji: "🖼️", label: "Museum", price: "Free", area: "Trafalgar Square",
                            content: "🌻 Van Gogh's Sunflowers\n🎨 Matches culture", position: [51.5089, -0.1283] },
    "Flat Iron Soho" => { kind: "eat", emoji: "🥩", label: "Steakhouse", price: "$$", area: "Soho",
                          content: "🥩 Great steak at a fair price\n🥩 Jean's wish", position: [51.5133, -0.1367] },
    "Tower of London" => { kind: "activity", emoji: "🏰", label: "Castle", price: "$$$", area: "Tower Hill",
                           content: "👑 The Crown Jewels\n🎨 Matches culture", position: [51.5081, -0.0759] },
    "Arabica Borough Market" => { kind: "eat", emoji: "🧆", label: "Lebanese", price: "$$", area: "Borough Market",
                                  content: "🥙 Levantine mezze under the market's arches\n🌱 Elyas' wish", position: [51.5052, -0.0906] },
    "Tate Modern" => { kind: "activity", emoji: "🎨", label: "Museum", price: "Free", area: "Bankside",
                       content: "🏭 Modern art in a power station\n🎨 Matches culture", position: [51.5076, -0.0994] },
    "Padella" => { kind: "eat", emoji: "🍝", label: "Italian", price: "$$", area: "Borough",
                   content: "🍝 Fresh pasta made every day\n🍝 Eve's wish", position: [51.5054, -0.0905] },
    "Hyde Park" => { kind: "activity", emoji: "🌳", label: "Park", price: "Free", area: "Kensington",
                     content: "🦢 The Serpentine lake\n🌿 Matches nature", position: [51.5073, -0.1657] },
    "The Churchill Arms" => { kind: "eat", emoji: "🍺", label: "Pub", price: "$$", area: "Kensington",
                              content: "🌸 A pub covered in flowers\n🐶 Dogs welcome", position: [51.5068, -0.1947] },
    "Portobello Road Market" => { kind: "activity", emoji: "🛍️", label: "Market", price: "Free", area: "Notting Hill",
                                  content: "🧳 Antiques and colourful houses\n🛍️ Matches shopping", position: [51.5150, -0.2050] }
  },
  days: {
    london_day => [["British Museum", "10:30", "13:00", "~15 min walk"],
                   ["Dishoom Covent Garden", "13:15", "14:30", "~10 min walk"],
                   ["National Gallery", "15:00", "17:00", "~15 min walk"],
                   ["Flat Iron Soho", "19:30", "21:00", nil]],
    london_day + 1 => [["Tower of London", "10:00", "12:30", "~20 min walk"],
                       ["Arabica Borough Market", "13:00", "14:15", "~15 min walk"],
                       ["Tate Modern", "14:45", "17:00", "~10 min walk"],
                       ["Padella", "19:30", "21:00", nil]],
    london_day + 2 => [["Hyde Park", "10:00", "11:30", "~20 min by bus"],
                       ["The Churchill Arms", "12:30", "14:00", "~15 min walk"],
                       ["Portobello Road Market", "14:30", "16:00", nil]]
  }
)

# ---- History: the Aidonow Team's Saturday night out, Sat 5 Dec 19:00 → 01:00 ----
saturday = Date.new(2026, 12, 5)
night = seed_event(
  organizer, guests, PREFERENCES,
  title: "Aidonow Team – Saturday night", destination: "Paris, France", category: "hangout",
  from: time_at(saturday, "19:00"), to: time_at(saturday + 1, "01:00"),
  places: {
    "Le Servan" => { kind: "eat", emoji: "🍷", label: "Bistro", price: "$$$", area: "11th arrondissement",
                     content: "👩‍🍳 Modern French bistro near the campus\n🍷 Matches foodie", position: [48.8586, 2.3812] },
    "Gossima Ping-Pong Bar" => { kind: "activity", emoji: "🏓", label: "Ping-pong bar", price: "$", area: "11th arrondissement",
                                 content: "📍 4 rue Victor Gelez, 75011 Paris\n🏓 Eight tables and two bars",
                                 position: [48.8659, 2.3826] }
  },
  days: {
    saturday => [["Le Servan", "19:30", "21:30", "~15 min walk"],
                 ["Gossima Ping-Pong Bar", "22:00", "01:00", nil]]
  }
)

events = [paris, london, night]
events.each { |event| puts "#{event.title}: #{event.time_from} → #{event.time_to}" }
puts "Members: #{everyone.map(&:email).join(', ')} / " \
     "#{Rails.env.production? ? 'SEED_PASSWORD (aido@aido.com, Jean: its own password if it already existed)' : PASSWORD}"
puts "Photos and real routes (Google): bin/rails suggestions:locate plans:routes EVENT_ID=#{events.map(&:id).join(',')}"
