# AIdonow

**AI suggests, the group decides.**

AIdonow is an app for groups (friends, families, travelers) who can't agree on an outing or a trip: where to eat, what to visit, where to go.

Each participant shares their preferences, the AI suggests a list of restaurants and places to visit, the group votes, and the app generates a day-by-day plan.

> Project built during the [Le Wagon](https://www.lewagon.com) bootcamp.

---

## How it works

1. **Create an event**: title, type (trip or activity), destination, departure and return dates.
2. **Invite your crew**: from your friends list or with a share link.
3. **Share your preferences**: each participant fills in their preferences for the event (food, interests, budget, notes). Everyone's preferences stay private.
4. **Run the AI**: once profiles are shared, the organizer runs the AI, which suggests restaurants and places to visit that fit the group.
5. **Vote**: each participant rates the suggestions (1 to 5 stars, or "No").
6. **Get the plan**: the AI builds a day-by-day itinerary from the top-rated suggestions.

---

## Tech stack

- Ruby on Rails 8.1
- PostgreSQL
- Devise (authentication)
- AI API for generating suggestions and the plan

---

## Installation

```bash
git clone <repo-url>
cd aidonow
bundle install
rails db:create db:migrate db:seed
```

Create a `.env` file at the root for the AI API key (never commit it):

```
API_KEY=your_key_here
```

Start the server:

```bash
bin/dev
```

The app runs at [http://localhost:3000](http://localhost:3000).

---

## Database

| Table | Columns |
|---|---|
| **users** | email, encrypted_password (Devise) |
| **events** | user_id, title, category, destination, time_from, time_to, invitation_link |
| **invitations** | event_id, user_id, status |
| **preferences** | event_id, user_id, foods, interests, budgets, notes |
| **suggestions** | event_id, content |
| **votes** | suggestion_id, user_id, rating |
| **results** | event_id, content |

**Associations**

- A **user** organizes many **events** and can be invited to many events (through **invitations**).
- An **event** has many **invitations**, **preferences** and **suggestions**, and one **result**.
- A **suggestion** has many **votes**.
- Suggestions belong to the event (not to a single preference), because the AI generates them from the whole group's preferences.

---

## Routes

| Verb | Path | Controller#action | Description |
|---|---|---|---|
| GET | `/` | pages#home | Home: new event and history |
| GET | `/users/sign_up` | devise/registrations#new | Sign up |
| GET | `/profile/edit` | profiles#edit | Edit profile |
| PATCH | `/profile` | profiles#update | Save profile |
| GET | `/events/new` | events#new | New event form |
| POST | `/events` | events#create | Create an event |
| GET | `/events/:id` | events#show | Show an event |
| GET | `/events/:event_id/invitations/new` | invitations#new | Invite page |
| POST | `/events/:event_id/invitations` | invitations#create | Invite friends |
| GET | `/events/:event_id/invitations` | invitations#index | Track shared profiles |
| GET | `/join/:token` | invitations#join | Join with the share link |
| PATCH | `/invitations/:id/remind` | invitations#remind | Send a reminder |
| GET | `/events/:event_id/preference/edit` | preferences#edit | Edit my preferences for the event |
| PATCH | `/events/:event_id/preference` | preferences#update | Save my preferences |
| POST | `/events/:event_id/suggestions` | suggestions#create | Run the AI |
| GET | `/events/:event_id/suggestions` | suggestions#index | See the suggestions |
| POST | `/events/:event_id/votes` | votes#create | Submit my votes |
| POST | `/events/:event_id/result` | results#create | Close the vote and generate the plan |
| GET | `/events/:event_id/result` | results#show | See the final plan |

---

## Team

- Daniel
- _to be completed_
