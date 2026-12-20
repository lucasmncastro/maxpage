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

ActiveRecord::Schema[8.1].define(version: 2026_01_01_000002) do
  create_table "max_page_deliveries", force: :cascade do |t|
    t.string "channel", null: false
    t.datetime "sent_at", precision: nil, null: false
    t.index ["channel", "sent_at"], name: "index_max_page_deliveries_on_channel_and_sent_at"
  end

  create_table "max_page_events", force: :cascade do |t|
    t.string "group_name"
    t.string "kind", null: false
    t.string "metric_key", limit: 255, null: false
    t.string "name", null: false
    t.datetime "occurred_at", precision: nil, null: false
    t.text "value_json"
    t.index ["metric_key"], name: "index_max_page_events_on_metric_key"
    t.index ["occurred_at"], name: "index_max_page_events_on_occurred_at"
  end

  create_table "max_page_metric_states", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "group_name"
    t.string "key", limit: 255, null: false
    t.datetime "last_changed_at", precision: nil
    t.datetime "last_checked_at", precision: nil
    t.datetime "last_notified_at", precision: nil
    t.datetime "last_sampled_at", precision: nil
    t.string "name", null: false
    t.boolean "ok", default: true, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "value_json"
    t.index ["key"], name: "index_max_page_metric_states_on_key", unique: true
  end

  create_table "max_page_mutes", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "level", null: false
    t.datetime "muted_until", precision: nil
    t.integer "push_subscription_id", null: false
    t.string "target", limit: 255
    t.datetime "updated_at", precision: nil, null: false
    t.index ["push_subscription_id"], name: "index_max_page_mutes_on_push_subscription_id"
  end

  create_table "max_page_push_subscriptions", force: :cascade do |t|
    t.string "auth", null: false
    t.datetime "created_at", precision: nil, null: false
    t.text "endpoint", null: false
    t.string "p256dh", null: false
    t.string "page", default: "default", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "user_agent"
    t.index ["endpoint"], name: "index_max_page_push_subscriptions_on_endpoint", unique: true
  end

  create_table "max_page_samples", force: :cascade do |t|
    t.datetime "checked_at", precision: nil, null: false
    t.string "metric_key", limit: 255, null: false
    t.boolean "ok", default: true, null: false
    t.text "value_json"
    t.index ["metric_key", "checked_at"], name: "index_max_page_samples_on_metric_key_and_checked_at"
  end
end
