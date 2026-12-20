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

ActiveRecord::Schema[8.1].define(version: 2026_01_01_000000) do
  create_table "max_page_push_subscriptions", force: :cascade do |t|
    t.string "auth", null: false
    t.datetime "created_at", precision: nil, null: false
    t.text "endpoint", null: false
    t.string "p256dh", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "user_agent"
    t.index ["endpoint"], name: "index_max_page_push_subscriptions_on_endpoint", unique: true
  end
end
