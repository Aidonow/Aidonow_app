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
    u.password = PASSWORD
  end
end
puts "#{users.size} friends: #{users.values.map(&:email).join(', ')}"

def seed_trip(organizer, destination:, from:, to:, guests:, title: nil)
  event = organizer.events.find_or_create_by!(destination: destination) do |e|
    e.title = title
    e.category = "trip"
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

puts "#{Event.count} trips, #{Invitation.count} invitations."
puts "Log in with any of them, e.g. lea@aidonow.test / #{PASSWORD}"
