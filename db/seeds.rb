# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end


# db/seeds.rb
# Lancer avec : rails db:seed   (ou rails db:reset pour repartir de zéro)

puts "Nettoyage de la base..."
# Ordre important : on supprime les tables dépendantes en premier
Vote.destroy_all
Result.destroy_all
Suggestion.destroy_all
Preference.destroy_all
Invitation.destroy_all
Event.destroy_all
User.destroy_all

# ---------------------------------------------------------------------------
# Utilisateurs (mot de passe requis par Devise)
# ---------------------------------------------------------------------------
puts "Création des utilisateurs..."
users_data = [
  { first_name: "Alice",  last_name: "Martin",  email: "alice@example.com",
    pref_foods: "italien, sushi",       pref_interests: "randonnée, musées",     pref_budget: "50-100" },
  { first_name: "Bob",    last_name: "Dupont",  email: "bob@example.com",
    pref_foods: "burgers, tacos",       pref_interests: "sport, jeux vidéo",     pref_budget: "20-50" },
  { first_name: "Chloé",  last_name: "Bernard", email: "chloe@example.com",
    pref_foods: "végétarien, libanais", pref_interests: "photographie, plage",   pref_budget: "50-100" },
  { first_name: "David",  last_name: "Petit",   email: "david@example.com",
    pref_foods: "français, grillades",  pref_interests: "cinéma, concerts",      pref_budget: "100-200" }
]

alice, bob, chloe, david = users_data.map do |attrs|
  User.create!(attrs.merge(password: "password123", password_confirmation: "password123"))
end

# ---------------------------------------------------------------------------
# Événements
# ---------------------------------------------------------------------------
puts "Création des événements..."
weekend = Event.create!(
  user_id:         alice.id,
  title:           "Week-end entre amis",
  category:        "voyage",
  destination:     "Lisbonne, Portugal",
  time_from:       Time.current + 30.days,
  time_to:         Time.current + 33.days,
  invitation_link: SecureRandom.hex(16)
)

dinner = Event.create!(
  user_id:         bob.id,
  title:           "Dîner d'anniversaire",
  category:        "restaurant",
  destination:     "Lille, France",
  time_from:       Time.current + 10.days,
  time_to:         Time.current + 10.days + 4.hours,
  invitation_link: SecureRandom.hex(16)
)

# ---------------------------------------------------------------------------
# Invitations (l'organisateur n'est pas invité à son propre événement)
# ---------------------------------------------------------------------------
puts "Création des invitations..."
Invitation.create!(event: weekend, user: bob,   status: "accepted")
Invitation.create!(event: weekend, user: chloe, status: "accepted")
Invitation.create!(event: weekend, user: david, status: "pending")

Invitation.create!(event: dinner, user: alice, status: "accepted")
Invitation.create!(event: dinner, user: chloe, status: "declined")

# ---------------------------------------------------------------------------
# Préférences par événement
# ---------------------------------------------------------------------------
puts "Création des préférences..."
Preference.create!(user_id: alice.id, event_id: weekend.id,
                   foods: "poisson, pastéis de nata", interests: "musées, balades",
                   budgets: "400", notes: "Pas de réveil trop tôt !")
Preference.create!(user_id: bob.id,   event_id: weekend.id,
                   foods: "viande, tapas",            interests: "vie nocturne, sport",
                   budgets: "300", notes: "")
Preference.create!(user_id: chloe.id, event_id: weekend.id,
                   foods: "végétarien",               interests: "photographie, plage",
                   budgets: "350", notes: "Allergique aux fruits à coque")

Preference.create!(user_id: bob.id,   event_id: dinner.id,
                   foods: "italien",                  interests: "ambiance calme",
                   budgets: "40", notes: "")
Preference.create!(user_id: alice.id, event_id: dinner.id,
                   foods: "sushi, italien",           interests: "terrasse",
                   budgets: "50", notes: "")

# ---------------------------------------------------------------------------
# Suggestions
# ---------------------------------------------------------------------------
puts "Création des suggestions..."
s1 = Suggestion.create!(event_id: weekend.id,
                        content: "Alfama : visite à pied, dîner fado et coucher de soleil au Miradouro.")
s2 = Suggestion.create!(event_id: weekend.id,
                        content: "Journée à Sintra : palais de Pena, Quinta da Regaleira, retour par Cascais.")
s3 = Suggestion.create!(event_id: weekend.id,
                        content: "Bairro Alto et LX Factory : street art, restaurants végétariens et bars.")

s4 = Suggestion.create!(event_id: dinner.id,
                        content: "Trattoria Da Marco : cuisine italienne, terrasse chauffée, 35 €/pers.")
s5 = Suggestion.create!(event_id: dinner.id,
                        content: "Sushi Zen : menu dégustation, ambiance calme, 45 €/pers.")

# ---------------------------------------------------------------------------
# Votes (rating de 1 à 5)
# ---------------------------------------------------------------------------
puts "Création des votes..."
[
  [s1, alice, 4], [s1, bob, 3], [s1, chloe, 5],
  [s2, alice, 5], [s2, bob, 4], [s2, chloe, 4],
  [s3, alice, 2], [s3, bob, 5], [s3, chloe, 4],
  [s4, bob,   5], [s4, alice, 4],
  [s5, bob,   3], [s5, alice, 5]
].each do |suggestion, user, rating|
  Vote.create!(suggestion_id: suggestion.id, user_id: user.id, rating: rating)
end

# ---------------------------------------------------------------------------
# Résultat (un seul pour l'événement déjà voté)
# ---------------------------------------------------------------------------
puts "Création des résultats..."
Result.create!(event_id: weekend.id,
               content: "Programme retenu : journée à Sintra (note moyenne 4,3), " \
                        "puis soirée à Alfama.")

puts "Terminé ! #{User.count} utilisateurs, #{Event.count} événements, " \
     "#{Invitation.count} invitations, #{Preference.count} préférences, " \
     "#{Suggestion.count} suggestions, #{Vote.count} votes, #{Result.count} résultats."
puts "Connexion de test : alice@example.com / password123"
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
