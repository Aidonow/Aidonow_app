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
             foods: { "french" => "like", "streetfood" => "like", "fastfood" => "avoid" },
             notes: "A classic Parisian brasserie and a walk along the Seine at sunset." },
  eve   => { interests: %w[culture terrace], budgets: "$$", constraints: [],
             foods: { "french" => "like", "italian" => "like", "seafood" => "avoid" },
             notes: "I'd love one big museum and a sunny terrace for lunch.",
             message: "So happy we're doing this!" },
  jean  => { interests: %w[foodie nightlife], budgets: "$$$", constraints: [],
             foods: { "traditional" => "like", "japanese" => "like", "fastfood" => "avoid" },
             notes: "A real bistro with steak frites, and a cocktail bar in the evening.",
             message: "I'm in charge of the wine 🍷" },
  elyas => { interests: %w[nature shopping], budgets: "$", constraints: %w[dog],
             foods: { "vegetarian" => "like", "lebanese" => "like", "steakhouse" => "avoid" },
             notes: "I'm vegetarian and bringing my dog, so places where dogs are welcome please.",
             message: "Arriving Saturday morning by train." }
}.each do |user, prefs|
  paris.preferences.find_or_initialize_by(user: user).update!(prefs)
end
puts "Paris weekend: demo@example.com (organizer), Eve, Jean and Elyas, all profiles shared."

puts "#{Event.count} trips, #{Invitation.count} invitations."
puts "Log in with any of them, e.g. lea@aidonow.test / #{PASSWORD}"
