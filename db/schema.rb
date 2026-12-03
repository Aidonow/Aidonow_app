# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_03_100000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "events", force: :cascade do |t|
    t.string "destination"
    t.bigint "user_id", null: false
    t.string "title"
    t.string "category"
    t.string "invitation_link"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "time_from"
    t.datetime "time_to"
    t.string "suggestions_status"
    t.datetime "vote_deadline"
    t.index ["user_id"], name: "index_events_on_user_id"
  end

  create_table "invitations", force: :cascade do |t|
    t.bigint "event_id", null: false
    t.bigint "user_id", null: false
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_invitations_on_event_id"
    t.index ["user_id"], name: "index_invitations_on_user_id"
  end

  create_table "preferences", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "event_id"
    t.string "foods"
    t.string "interests"
    t.string "budgets"
    t.string "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "constraints"
    t.string "message"
    t.datetime "voted_at"
    t.index ["event_id"], name: "index_preferences_on_event_id"
    t.index ["user_id"], name: "index_preferences_on_user_id"
  end

  create_table "results", force: :cascade do |t|
    t.bigint "event_id", null: false
    t.string "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_results_on_event_id"
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.binary "payload", null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "suggestions", force: :cascade do |t|
    t.bigint "event_id", null: false
    t.string "content"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name"
    t.string "kind", default: "eat", null: false
    t.string "emoji"
    t.string "label"
    t.string "price"
    t.string "area"
    t.index ["event_id", "kind"], name: "index_suggestions_on_event_id_and_kind"
    t.index ["event_id"], name: "index_suggestions_on_event_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "username"
    t.string "avatar"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "votes", force: :cascade do |t|
    t.bigint "suggestion_id", null: false
    t.integer "rating"
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["suggestion_id", "user_id"], name: "index_votes_on_suggestion_id_and_user_id", unique: true
    t.index ["suggestion_id"], name: "index_votes_on_suggestion_id"
    t.index ["user_id"], name: "index_votes_on_user_id"
  end

  add_foreign_key "events", "users"
  add_foreign_key "invitations", "events"
  add_foreign_key "invitations", "users"
  add_foreign_key "preferences", "events"
  add_foreign_key "preferences", "users"
  add_foreign_key "results", "events"
  add_foreign_key "suggestions", "events"
  add_foreign_key "votes", "suggestions"
  add_foreign_key "votes", "users"
end
