# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end

# ---- Demo: a London trip with AI suggestions to vote on (prototypes 07 & 08) ----
lea  = User.find_or_create_by!(email: "lea@aidonow.test")  { |u| u.password = "secret123" }
hugo = User.find_or_create_by!(email: "hugo@aidonow.test") { |u| u.password = "secret123" }

london = lea.events.find_or_create_by!(title: "London weekend") do |e|
  e.destination = "London"
  e.category = "trip"
  e.time_from = 10.days.from_now.change(hour: 10)
  e.time_to = 11.days.from_now.change(hour: 18)
end
london.invitations.find_or_create_by!(user: hugo)

[
  { kind: "eat", name: "Mezze Lane", emoji: "🧆", label: "Lebanese", price: "£", area: "Bankside",
    content: "📍 200 m from Tate Modern\n🌱 Vegetarian options\n❤️ A favourite cuisine in the group" },
  { kind: "eat", name: "Saigon Corner", emoji: "🍜", label: "Vietnamese", price: "£", area: "Borough",
    content: "📍 150 m from Borough Market" },
  { kind: "eat", name: "Thames Taqueria", emoji: "🌮", label: "Mexican", price: "£", area: "South Bank",
    content: "🌱 Vegan tacos\n🚶 On the riverside walk" },
  { kind: "visit", name: "Tate Modern", emoji: "🏛️", label: "Museum", price: "Free", area: "Bankside",
    content: "🎨 Modern art, loved by 3 of you\n☔ Good plan if it rains" },
  { kind: "visit", name: "Borough Market", emoji: "🧀", label: "Market", price: "Free", area: "Southwark",
    content: "🍓 Street food to share" },
  { kind: "visit", name: "Sky Garden", emoji: "🌳", label: "Viewpoint", price: "Free, book ahead", area: "City",
    content: "🌇 Best view over London" }
].each do |attrs|
  london.suggestions.find_or_create_by!(name: attrs[:name]) { |s| s.assign_attributes(attrs) }
end

mezze = london.suggestions.find_by(name: "Mezze Lane")
mezze.votes.find_or_create_by!(user: hugo) { |v| v.rating = Vote::RATINGS["love"] }

puts "Seeded demo trip: log in as lea@aidonow.test / secret123"
