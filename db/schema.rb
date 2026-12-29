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

ActiveRecord::Schema[8.1].define(version: 2026_12_29_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "unaccent"

  create_table "action_push_native_devices", force: :cascade do |t|
    t.string "name"
    t.string "platform", null: false
    t.string "token", null: false
    t.string "owner_type"
    t.bigint "owner_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_action_push_native_devices_on_owner"
    t.index ["token"], name: "index_action_push_native_devices_on_token", unique: true
  end

  create_table "action_text_rich_texts", force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "ahoy_events", force: :cascade do |t|
    t.bigint "visit_id"
    t.bigint "user_id"
    t.string "name"
    t.jsonb "properties"
    t.datetime "time"
    t.index ["name", "time"], name: "index_ahoy_events_on_name_and_time"
    t.index ["properties"], name: "index_ahoy_events_on_properties", opclass: :jsonb_path_ops, using: :gin
    t.index ["time"], name: "index_ahoy_events_on_time"
    t.index ["user_id"], name: "index_ahoy_events_on_user_id"
    t.index ["visit_id"], name: "index_ahoy_events_on_visit_id"
  end

  create_table "ahoy_visits", force: :cascade do |t|
    t.string "visit_token"
    t.string "visitor_token"
    t.bigint "user_id"
    t.string "ip"
    t.text "user_agent"
    t.text "referrer"
    t.string "referring_domain"
    t.text "landing_page"
    t.string "browser"
    t.string "os"
    t.string "device_type"
    t.string "country"
    t.string "utm_source"
    t.string "utm_medium"
    t.string "utm_content"
    t.string "utm_campaign"
    t.string "platform"
    t.string "app_version"
    t.datetime "started_at"
    t.index ["started_at"], name: "index_ahoy_visits_on_started_at"
    t.index ["user_id"], name: "index_ahoy_visits_on_user_id"
    t.index ["visit_token"], name: "index_ahoy_visits_on_visit_token", unique: true
    t.index ["visitor_token", "started_at"], name: "index_ahoy_visits_on_visitor_token_and_started_at"
  end

  create_table "ai_moderation_reviews", force: :cascade do |t|
    t.string "reviewable_type", null: false
    t.bigint "reviewable_id", null: false
    t.bigint "user_id"
    t.integer "status", default: 0, null: false
    t.string "severity", default: "none", null: false
    t.string "recommended_action", default: "allow", null: false
    t.string "categories", default: [], null: false, array: true
    t.float "score", default: 0.0, null: false
    t.string "summary"
    t.string "model"
    t.jsonb "raw_response", default: {}, null: false
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["categories"], name: "index_ai_moderation_reviews_on_categories", using: :gin
    t.index ["reviewable_id"], name: "index_ai_moderation_reviews_open_high_posts", where: "(((reviewable_type)::text = 'Post'::text) AND ((severity)::text = 'high'::text) AND (status <> ALL (ARRAY[1, 4])))"
    t.index ["reviewable_type", "reviewable_id"], name: "index_ai_moderation_reviews_on_reviewable"
    t.index ["reviewed_at"], name: "index_ai_moderation_reviews_on_reviewed_at"
    t.index ["severity"], name: "index_ai_moderation_reviews_on_severity"
    t.index ["status"], name: "index_ai_moderation_reviews_on_status"
    t.index ["user_id"], name: "index_ai_moderation_reviews_on_user_id"
  end

  create_table "ambassador_applications", force: :cascade do |t|
    t.bigint "user_id"
    t.string "name", limit: 120, null: false
    t.string "email", limit: 255, null: false
    t.string "phone", limit: 40
    t.string "country", limit: 2, null: false
    t.string "city", limit: 120
    t.string "reach", default: [], null: false, array: true
    t.text "message"
    t.string "source", limit: 60
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country"], name: "index_ambassador_applications_on_country"
    t.index ["created_at"], name: "index_ambassador_applications_on_created_at"
    t.index ["user_id"], name: "index_ambassador_applications_on_user_id"
  end

  create_table "announcements", force: :cascade do |t|
    t.integer "kind", default: 0, null: false
    t.string "kicker", limit: 80
    t.string "title", limit: 160, null: false
    t.text "body"
    t.bigint "user_id"
    t.datetime "published_at"
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind"], name: "index_announcements_on_kind"
    t.index ["published_at"], name: "index_announcements_on_published_at"
    t.index ["user_id"], name: "index_announcements_on_user_id"
  end

  create_table "api_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "page_id"
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "token_hint", null: false
    t.string "scopes", default: "posts:write posts:read", null: false
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["page_id"], name: "index_api_tokens_on_page_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "app_releases", force: :cascade do |t|
    t.string "platform", null: false
    t.string "latest_version"
    t.string "minimum_version"
    t.datetime "reminded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["platform"], name: "index_app_releases_on_platform", unique: true
  end

  create_table "app_waitlist_entries", force: :cascade do |t|
    t.string "email", null: false
    t.string "platform", default: "both", null: false
    t.string "source"
    t.string "ip_hash"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "confirmed_at"
    t.datetime "ios_notified_at"
    t.datetime "android_notified_at"
    t.index "lower((email)::text)", name: "index_app_waitlist_entries_on_lower_email", unique: true
    t.index ["created_at"], name: "index_app_waitlist_entries_on_created_at"
  end

  create_table "bible_habits", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "plan_slug", default: "chapter-a-day", null: false
    t.jsonb "plan_positions", default: {}, null: false
    t.string "time_zone", default: "Africa/Lagos", null: false
    t.integer "current_streak", default: 0, null: false
    t.integer "longest_streak", default: 0, null: false
    t.integer "days_read", default: 0, null: false
    t.date "last_read_on"
    t.date "last_prayed_on"
    t.boolean "show_streak", default: true, null: false
    t.date "card_collapsed_on"
    t.date "card_hidden_on"
    t.boolean "reminder_enabled", default: true, null: false
    t.integer "reminder_minute", default: 420, null: false
    t.datetime "next_reminder_at"
    t.date "last_reminded_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "feed_card", default: "compact", null: false
    t.date "card_expanded_on"
    t.index ["last_read_on"], name: "index_bible_habits_on_last_read_on"
    t.index ["next_reminder_at"], name: "index_bible_habits_on_next_reminder_at", where: "reminder_enabled"
    t.index ["user_id"], name: "index_bible_habits_on_user_id", unique: true
  end

  create_table "bible_quiz_questions", force: :cascade do |t|
    t.string "kind", limit: 32, null: false
    t.text "prompt", null: false
    t.jsonb "choices", default: [], null: false
    t.integer "correct_index", null: false
    t.string "reference", limit: 80
    t.text "explanation"
    t.string "difficulty", limit: 16, default: "medium"
    t.string "fingerprint", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "theme", limit: 32
    t.integer "flags_count", default: 0, null: false
    t.string "verse_key", limit: 80
    t.string "content_key", limit: 255
    t.index ["content_key"], name: "index_bible_quiz_questions_on_content_key"
    t.index ["fingerprint"], name: "index_bible_quiz_questions_on_fingerprint", unique: true
    t.index ["kind"], name: "index_bible_quiz_questions_on_kind"
    t.index ["theme", "difficulty"], name: "index_bible_quiz_questions_on_theme_and_difficulty"
    t.index ["theme"], name: "index_bible_quiz_questions_on_theme"
    t.index ["verse_key"], name: "index_bible_quiz_questions_on_verse_key"
  end

  create_table "bible_reading_days", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.date "read_on", null: false
    t.string "plan_slug"
    t.string "first_chapter"
    t.string "source", null: false
    t.integer "portions_completed", default: 0, null: false
    t.datetime "prayed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["read_on"], name: "index_bible_reading_days_on_read_on"
    t.index ["user_id", "read_on"], name: "index_bible_reading_days_on_user_id_and_read_on", unique: true
  end

  create_table "bible_verses", force: :cascade do |t|
    t.text "text", null: false
    t.string "reference"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_bible_verses_on_active"
    t.index ["position"], name: "index_bible_verses_on_position"
  end

  create_table "bookmarks", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "post_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id"], name: "index_bookmarks_on_post_id"
    t.index ["user_id", "post_id"], name: "index_bookmarks_on_user_id_and_post_id", unique: true
    t.index ["user_id"], name: "index_bookmarks_on_user_id"
  end

  create_table "bot_items", force: :cascade do |t|
    t.bigint "bot_source_id", null: false
    t.string "bot", null: false
    t.string "topic"
    t.string "title", null: false
    t.text "summary"
    t.string "url", null: false
    t.string "url_digest", null: false
    t.string "image_url"
    t.jsonb "details", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.string "skip_reason"
    t.integer "likes_count", default: 0, null: false
    t.datetime "published_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bot_source_id"], name: "index_bot_items_on_bot_source_id"
    t.index ["status", "bot", "published_at"], name: "index_bot_items_on_status_and_bot_and_published_at"
    t.index ["status", "published_at"], name: "index_bot_items_on_status_and_published_at"
    t.index ["url_digest"], name: "index_bot_items_on_url_digest", unique: true
  end

  create_table "bot_sources", force: :cascade do |t|
    t.string "bot", null: false
    t.string "topic"
    t.string "name", null: false
    t.string "url", null: false
    t.string "format", default: "rss", null: false
    t.boolean "active", default: true, null: false
    t.datetime "last_fetched_at"
    t.string "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bot", "active"], name: "index_bot_sources_on_bot_and_active"
    t.index ["url"], name: "index_bot_sources_on_url", unique: true
  end

  create_table "brethren_cards", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "church_or_assembly"
    t.text "bio"
    t.string "occupation"
    t.string "whatsapp_number"
    t.string "email"
    t.boolean "is_complete", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "email_visibility", default: 0, null: false
    t.integer "whatsapp_visibility", default: 0, null: false
    t.index ["user_id"], name: "index_brethren_cards_on_user_id", unique: true
  end

  create_table "brethren_pack_members", force: :cascade do |t|
    t.bigint "brethren_pack_id", null: false
    t.bigint "user_id", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["brethren_pack_id", "user_id"], name: "index_brethren_pack_members_on_brethren_pack_id_and_user_id", unique: true
    t.index ["brethren_pack_id"], name: "index_brethren_pack_members_on_brethren_pack_id"
    t.index ["user_id"], name: "index_brethren_pack_members_on_user_id"
  end

  create_table "brethren_packs", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.text "description"
    t.string "slug", null: false
    t.datetime "featured_at"
    t.integer "members_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["featured_at"], name: "index_brethren_packs_on_featured_at"
    t.index ["slug"], name: "index_brethren_packs_on_slug", unique: true
    t.index ["user_id"], name: "index_brethren_packs_on_user_id"
  end

  create_table "broadcasts", force: :cascade do |t|
    t.string "subject", limit: 200, null: false
    t.string "preheader", limit: 200
    t.bigint "sender_id"
    t.integer "status", default: 0, null: false
    t.datetime "sent_at"
    t.integer "recipients_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sender_id"], name: "index_broadcasts_on_sender_id"
    t.index ["status"], name: "index_broadcasts_on_status"
  end

  create_table "brotherly_uses", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.date "day", null: false
    t.integer "uses", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "day"], name: "index_brotherly_uses_on_user_id_and_day", unique: true
    t.index ["user_id"], name: "index_brotherly_uses_on_user_id"
  end

  create_table "card_events", force: :cascade do |t|
    t.bigint "owner_id", null: false
    t.bigint "viewer_id"
    t.string "guest_key", limit: 64
    t.integer "kind", null: false
    t.date "happened_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id", "happened_on"], name: "index_card_events_on_owner_id_and_happened_on"
    t.index ["owner_id", "kind", "guest_key", "happened_on"], name: "index_card_events_guest_once_a_day", unique: true, where: "(guest_key IS NOT NULL)"
    t.index ["owner_id", "kind", "viewer_id", "happened_on"], name: "index_card_events_member_once_a_day", unique: true, where: "(viewer_id IS NOT NULL)"
    t.index ["owner_id"], name: "index_card_events_on_owner_id"
    t.index ["viewer_id"], name: "index_card_events_on_viewer_id"
  end

  create_table "celebrations", force: :cascade do |t|
    t.string "name", null: false
    t.string "preset_key"
    t.string "greeting_title", null: false
    t.text "message"
    t.string "scripture_reference"
    t.text "scripture_text"
    t.string "hashtag"
    t.string "accent_color", default: "#0e5c43", null: false
    t.string "emblem"
    t.string "effect", default: "none", null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "time_zone", default: "Africa/Lagos", null: false
    t.integer "audience", default: 0, null: false
    t.string "country_codes", default: [], null: false, array: true
    t.bigint "post_id"
    t.boolean "share_card", default: true, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id"], name: "index_celebrations_on_post_id"
    t.index ["preset_key"], name: "index_celebrations_on_preset_key", unique: true
    t.index ["status", "ends_at"], name: "index_celebrations_on_status_and_ends_at"
  end

  create_table "certifications", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", limit: 150, null: false
    t.string "issuer", limit: 120
    t.date "issued_on"
    t.date "expires_on"
    t.string "credential_url", limit: 500
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_certifications_on_user_id"
  end

  create_table "chapter_notes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "slug", limit: 80, null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "slug"], name: "index_chapter_notes_on_user_id_and_slug", unique: true
  end

  create_table "chapter_prayers", force: :cascade do |t|
    t.string "slug", limit: 80, null: false
    t.string "reference", limit: 80, null: false
    t.text "body", null: false
    t.jsonb "verses", default: [], null: false
    t.string "model", limit: 80
    t.datetime "generated_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "version", default: 1, null: false
    t.text "burden"
    t.jsonb "points", default: [], null: false
    t.jsonb "key_verses", default: [], null: false
    t.jsonb "themes", default: [], null: false
    t.index ["slug"], name: "index_chapter_prayers_on_slug", unique: true
    t.index ["version"], name: "index_chapter_prayers_on_version"
  end

  create_table "church_history_eras", force: :cascade do |t|
    t.string "slug", limit: 32, null: false
    t.text "summary"
    t.datetime "generated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_church_history_eras_on_slug", unique: true
  end

  create_table "church_history_figures", force: :cascade do |t|
    t.string "name", limit: 120, null: false
    t.string "slug", limit: 120, null: false
    t.integer "era", default: 0, null: false
    t.integer "birth_year"
    t.integer "death_year"
    t.string "claim", limit: 240
    t.text "featured_quote"
    t.text "bio"
    t.datetime "bio_generated_at"
    t.integer "sort_order", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["era"], name: "index_church_history_figures_on_era"
    t.index ["slug"], name: "index_church_history_figures_on_slug", unique: true
  end

  create_table "cities", force: :cascade do |t|
    t.integer "geonames_id", null: false
    t.string "name", null: false
    t.string "ascii_name", null: false
    t.string "admin1_code", limit: 20
    t.string "admin1_name"
    t.string "country_code", limit: 2, null: false
    t.string "country_name", null: false
    t.float "lat", null: false
    t.float "lng", null: false
    t.bigint "population", default: 0, null: false
    t.string "search_key", null: false
    t.text "search_tokens", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country_code", "population"], name: "index_cities_on_country_code_and_population"
    t.index ["geonames_id"], name: "index_cities_on_geonames_id", unique: true
    t.index ["lat", "lng"], name: "index_cities_on_lat_and_lng"
    t.index ["search_key"], name: "index_cities_on_search_key", opclass: :text_pattern_ops
    t.index ["search_tokens"], name: "index_cities_on_search_tokens", opclass: :gin_trgm_ops, using: :gin
  end

  create_table "city_changes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "from_city_id"
    t.bigint "to_city_id"
    t.boolean "counted", default: false, null: false
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_city_changes_on_created_at"
    t.index ["user_id", "created_at"], name: "index_city_changes_on_user_id_and_created_at"
  end

  create_table "close_friendships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "friend_id", null: false
    t.datetime "created_at", null: false
    t.index ["friend_id"], name: "index_close_friendships_on_friend_id"
    t.index ["user_id", "friend_id"], name: "index_close_friendships_on_user_id_and_friend_id", unique: true
  end

  create_table "comments", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "post_id", null: false
    t.bigint "parent_comment_id"
    t.text "content"
    t.datetime "edited_at"
    t.datetime "deleted_at"
    t.boolean "flagged", default: false, null: false
    t.integer "likes_count", default: 0, null: false
    t.integer "replies_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "moderation_status", default: 0, null: false
    t.string "moderation_blocked_reason", limit: 280
    t.string "gif_url"
    t.integer "gif_width"
    t.integer "gif_height"
    t.string "gif_title"
    t.tsvector "searchable"
    t.index ["created_at"], name: "index_comments_live_created_at", order: :desc, where: "((deleted_at IS NULL) AND (moderation_status = 0))"
    t.index ["deleted_at"], name: "index_comments_on_deleted_at"
    t.index ["flagged"], name: "index_comments_on_flagged"
    t.index ["moderation_status"], name: "index_comments_on_moderation_status"
    t.index ["parent_comment_id"], name: "index_comments_on_parent_comment_id"
    t.index ["post_id", "created_at"], name: "index_comments_on_post_id_and_created_at"
    t.index ["post_id"], name: "index_comments_on_post_id"
    t.index ["searchable"], name: "index_comments_search_live", where: "((deleted_at IS NULL) AND (moderation_status = 0))", using: :gin
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "communities", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.bigint "owner_id", null: false
    t.string "invite_code", null: false
    t.integer "members_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "kind", default: 0, null: false
    t.bigint "parent_id"
    t.boolean "public_page", default: false, null: false
    t.string "meeting_times"
    t.string "location"
    t.string "accent", default: "mint", null: false
    t.index ["invite_code"], name: "index_communities_on_invite_code", unique: true
    t.index ["owner_id"], name: "index_communities_on_owner_id"
    t.index ["parent_id"], name: "index_communities_on_parent_id"
    t.index ["slug"], name: "index_communities_on_slug", unique: true
  end

  create_table "community_acks", force: :cascade do |t|
    t.bigint "community_breath_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.index ["community_breath_id", "user_id"], name: "index_community_acks_on_community_breath_id_and_user_id", unique: true
    t.index ["community_breath_id"], name: "index_community_acks_on_community_breath_id"
    t.index ["user_id"], name: "index_community_acks_on_user_id"
  end

  create_table "community_asks", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.integer "kind", default: 0, null: false
    t.string "title", limit: 120, null: false
    t.string "details", limit: 1000
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "closed_at"], name: "index_community_asks_on_community_id_and_closed_at"
    t.index ["community_id"], name: "index_community_asks_on_community_id"
    t.index ["user_id"], name: "index_community_asks_on_user_id"
  end

  create_table "community_breaths", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "pinned_at"
    t.boolean "welcome", default: false, null: false
    t.bigint "channel_id"
    t.integer "replies_count", default: 0, null: false
    t.datetime "edited_at"
    t.datetime "must_read_at"
    t.string "imported_name"
    t.string "imported_from"
    t.index ["channel_id"], name: "index_community_breaths_on_channel_id"
    t.index ["community_id", "created_at"], name: "index_community_breaths_on_community_id_and_created_at"
    t.index ["community_id", "must_read_at"], name: "index_community_breaths_on_community_id_and_must_read_at", where: "(must_read_at IS NOT NULL)"
    t.index ["community_id"], name: "index_community_breaths_on_community_id"
    t.index ["user_id"], name: "index_community_breaths_on_user_id"
  end

  create_table "community_channel_members", force: :cascade do |t|
    t.bigint "community_channel_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_channel_id", "user_id"], name: "index_community_channel_members_once", unique: true
    t.index ["community_channel_id"], name: "index_community_channel_members_on_community_channel_id"
    t.index ["user_id"], name: "index_community_channel_members_on_user_id"
  end

  create_table "community_channels", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "posting", default: 0, null: false
    t.boolean "private", default: false, null: false
    t.index ["community_id", "slug"], name: "index_community_channels_on_community_id_and_slug", unique: true
    t.index ["community_id"], name: "index_community_channels_on_community_id"
  end

  create_table "community_checkins", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.date "week_on", null: false
    t.string "goal", limit: 280, null: false
    t.string "outcome", limit: 500
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "user_id", "week_on"], name: "index_community_checkins_one_per_week", unique: true
    t.index ["community_id"], name: "index_community_checkins_on_community_id"
    t.index ["user_id"], name: "index_community_checkins_on_user_id"
  end

  create_table "community_email_invites", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "inviter_id", null: false
    t.string "email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "email"], name: "index_community_email_invites_on_community_id_and_email", unique: true
    t.index ["community_id"], name: "index_community_email_invites_on_community_id"
    t.index ["inviter_id"], name: "index_community_email_invites_on_inviter_id"
  end

  create_table "community_event_rsvps", force: :cascade do |t|
    t.bigint "community_event_id", null: false
    t.bigint "user_id", null: false
    t.integer "answer", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "checked_in_at"
    t.index ["community_event_id", "user_id"], name: "index_community_event_rsvps_once", unique: true
    t.index ["community_event_id"], name: "index_community_event_rsvps_on_community_event_id"
    t.index ["user_id"], name: "index_community_event_rsvps_on_user_id"
  end

  create_table "community_event_slots", force: :cascade do |t|
    t.bigint "community_event_id", null: false
    t.bigint "user_id"
    t.string "label", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_event_id"], name: "index_community_event_slots_on_community_event_id"
    t.index ["user_id"], name: "index_community_event_slots_on_user_id"
  end

  create_table "community_events", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.text "details"
    t.string "location"
    t.datetime "starts_at", null: false
    t.datetime "ends_at"
    t.datetime "reminded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "starts_at"], name: "index_community_events_on_community_id_and_starts_at"
    t.index ["community_id"], name: "index_community_events_on_community_id"
    t.index ["user_id"], name: "index_community_events_on_user_id"
  end

  create_table "community_join_requests", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "user_id"], name: "index_community_join_requests_on_community_id_and_user_id", unique: true
    t.index ["community_id"], name: "index_community_join_requests_on_community_id"
    t.index ["user_id"], name: "index_community_join_requests_on_user_id"
  end

  create_table "community_memberships", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.integer "role", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "last_read_at"
    t.jsonb "channel_reads", default: {}, null: false
    t.integer "notify", default: 0, null: false
    t.jsonb "muted_channel_ids", default: [], null: false
    t.datetime "introduced_at"
    t.datetime "last_seen_at"
    t.index ["community_id", "user_id"], name: "index_community_memberships_on_community_id_and_user_id", unique: true
    t.index ["community_id"], name: "index_community_memberships_on_community_id"
    t.index ["user_id"], name: "index_community_memberships_on_user_id"
  end

  create_table "community_poll_options", force: :cascade do |t|
    t.bigint "community_poll_id", null: false
    t.string "text", null: false
    t.integer "position", default: 0, null: false
    t.integer "votes_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_poll_id"], name: "index_community_poll_options_on_community_poll_id"
  end

  create_table "community_poll_votes", force: :cascade do |t|
    t.bigint "community_poll_id", null: false
    t.bigint "community_poll_option_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_poll_id", "user_id"], name: "index_community_poll_votes_once", unique: true
    t.index ["community_poll_id"], name: "index_community_poll_votes_on_community_poll_id"
    t.index ["community_poll_option_id"], name: "index_community_poll_votes_on_community_poll_option_id"
    t.index ["user_id"], name: "index_community_poll_votes_on_user_id"
  end

  create_table "community_polls", force: :cascade do |t|
    t.bigint "community_breath_id", null: false
    t.datetime "closes_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_breath_id"], name: "index_community_polls_on_community_breath_id", unique: true
  end

  create_table "community_prayer_amens", force: :cascade do |t|
    t.bigint "community_prayer_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_prayer_id", "user_id"], name: "idx_on_community_prayer_id_user_id_41e3d5df26", unique: true
    t.index ["community_prayer_id"], name: "index_community_prayer_amens_on_community_prayer_id"
    t.index ["user_id"], name: "index_community_prayer_amens_on_user_id"
  end

  create_table "community_prayers", force: :cascade do |t|
    t.bigint "community_id", null: false
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.text "details"
    t.integer "status", default: 0, null: false
    t.datetime "answered_at"
    t.integer "amens_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_id", "status"], name: "index_community_prayers_on_community_id_and_status"
    t.index ["community_id"], name: "index_community_prayers_on_community_id"
    t.index ["user_id"], name: "index_community_prayers_on_user_id"
  end

  create_table "community_reactions", force: :cascade do |t|
    t.string "reactable_type", null: false
    t.bigint "reactable_id", null: false
    t.bigint "user_id", null: false
    t.string "emoji", limit: 16, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reactable_type", "reactable_id", "user_id", "emoji"], name: "index_community_reactions_once_each", unique: true
    t.index ["reactable_type", "reactable_id"], name: "index_community_reactions_on_reactable"
    t.index ["user_id"], name: "index_community_reactions_on_user_id"
  end

  create_table "community_replies", force: :cascade do |t|
    t.bigint "community_breath_id", null: false
    t.bigint "user_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "edited_at"
    t.string "imported_name"
    t.index ["community_breath_id"], name: "index_community_replies_on_community_breath_id"
    t.index ["user_id"], name: "index_community_replies_on_user_id"
  end

  create_table "community_saves", force: :cascade do |t|
    t.bigint "community_breath_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["community_breath_id", "user_id"], name: "index_community_saves_once", unique: true
    t.index ["community_breath_id"], name: "index_community_saves_on_community_breath_id"
    t.index ["user_id"], name: "index_community_saves_on_user_id"
  end

  create_table "connection_requests", force: :cascade do |t|
    t.bigint "sender_id", null: false
    t.bigint "receiver_id", null: false
    t.integer "status", default: 0, null: false
    t.text "message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "via_around", default: false, null: false
    t.index ["receiver_id"], name: "index_connection_requests_on_receiver_id"
    t.index ["sender_id", "created_at"], name: "index_connection_requests_via_around", where: "via_around"
    t.index ["sender_id", "receiver_id"], name: "index_connection_requests_on_sender_id_and_receiver_id", unique: true
    t.index ["sender_id"], name: "index_connection_requests_on_sender_id"
    t.index ["status"], name: "index_connection_requests_on_status"
  end

  create_table "contact_shares", force: :cascade do |t|
    t.bigint "owner_id", null: false
    t.bigint "viewer_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id", "viewer_id"], name: "index_contact_shares_on_owner_id_and_viewer_id", unique: true
    t.index ["viewer_id"], name: "index_contact_shares_on_viewer_id"
  end

  create_table "conversation_participants", force: :cascade do |t|
    t.bigint "conversation_id", null: false
    t.bigint "user_id", null: false
    t.datetime "last_read_at"
    t.datetime "archived_at"
    t.datetime "muted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id", "user_id"], name: "index_conversation_participants_unique_pair", unique: true
    t.index ["conversation_id"], name: "index_conversation_participants_on_conversation_id"
    t.index ["user_id", "archived_at"], name: "index_conversation_participants_on_user_id_and_archived_at"
    t.index ["user_id"], name: "index_conversation_participants_on_user_id"
  end

  create_table "conversations", force: :cascade do |t|
    t.datetime "last_message_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["last_message_at"], name: "index_conversations_on_last_message_at"
  end

  create_table "daily_leaderboards", force: :cascade do |t|
    t.date "board_on", null: false
    t.bigint "post_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["board_on"], name: "index_daily_leaderboards_on_board_on", unique: true
  end

  create_table "donations", force: :cascade do |t|
    t.bigint "user_id"
    t.integer "amount_minor", null: false
    t.string "currency", limit: 3, default: "NGN", null: false
    t.string "frequency", limit: 16, default: "one_time", null: false
    t.string "status", limit: 16, default: "pending", null: false
    t.string "reference", null: false
    t.string "email", null: false
    t.string "name"
    t.boolean "anonymous", default: false, null: false
    t.text "message"
    t.string "paystack_plan_code"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reference"], name: "index_donations_on_reference", unique: true
    t.index ["status", "paid_at"], name: "index_donations_on_status_and_paid_at"
    t.index ["user_id"], name: "index_donations_on_user_id"
  end

  create_table "educations", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "school", limit: 120, null: false
    t.string "qualification", limit: 100
    t.string "field_of_study", limit: 100
    t.integer "start_year"
    t.integer "end_year"
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_educations_on_user_id"
  end

  create_table "experiences", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", limit: 100, null: false
    t.string "organization", limit: 100, null: false
    t.string "employment_type", limit: 30
    t.string "location", limit: 100
    t.date "start_on", null: false
    t.date "end_on"
    t.boolean "current", default: false, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "organization_key"
    t.string "title_key"
    t.bigint "page_id"
    t.boolean "listed_on_page", default: false, null: false
    t.index ["organization_key"], name: "index_experiences_on_organization_key"
    t.index ["page_id"], name: "index_experiences_on_page_id", where: "(page_id IS NOT NULL)"
    t.index ["title_key"], name: "index_experiences_on_title_key"
    t.index ["user_id", "start_on"], name: "index_experiences_on_user_id_and_start_on"
    t.index ["user_id"], name: "index_experiences_on_user_id"
  end

  create_table "feedback_campaigns", force: :cascade do |t|
    t.string "title", limit: 160, null: false
    t.integer "rating_kind", default: 0, null: false
    t.string "follow_up_prompt", limit: 200
    t.string "choice_question", limit: 200
    t.string "choice_options", default: [], null: false, array: true
    t.integer "audience", default: 0, null: false
    t.boolean "also_push", default: false, null: false
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.datetime "launched_at"
    t.datetime "delivered_at"
    t.datetime "closed_at"
    t.integer "targeted_count", default: 0, null: false
    t.integer "responses_count", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "questions", default: [], null: false
    t.boolean "also_email", default: false, null: false
    t.index ["created_by_id"], name: "index_feedback_campaigns_on_created_by_id"
    t.index ["launched_at", "starts_at"], name: "index_feedback_campaigns_on_launched_at_and_starts_at"
  end

  create_table "feedback_responses", force: :cascade do |t|
    t.bigint "feedback_campaign_id", null: false
    t.bigint "user_id", null: false
    t.integer "rating"
    t.text "comment"
    t.string "choice", limit: 120
    t.string "platform", limit: 20
    t.datetime "submitted_at"
    t.datetime "declined_at"
    t.datetime "snoozed_until"
    t.integer "snooze_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "answers", default: {}, null: false
    t.index ["feedback_campaign_id", "submitted_at"], name: "index_feedback_responses_on_campaign_and_submitted"
    t.index ["user_id", "feedback_campaign_id"], name: "index_feedback_responses_on_user_id_and_feedback_campaign_id", unique: true
  end

  create_table "fellowship_games", force: :cascade do |t|
    t.bigint "host_id", null: false
    t.bigint "guest_id"
    t.bigint "invitee_id"
    t.bigint "left_by_id"
    t.integer "status", default: 0, null: false
    t.string "theme", limit: 30, null: false
    t.string "passage_ids", default: [], null: false, array: true
    t.integer "round_index", default: 0, null: false
    t.jsonb "rounds", default: [], null: false
    t.jsonb "prayers", default: {}, null: false
    t.bigint "prayed_ids", default: [], null: false, array: true
    t.jsonb "seen", default: {}, null: false
    t.jsonb "audio", default: {}, null: false
    t.bigint "rematch_id"
    t.datetime "expires_at", null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["guest_id"], name: "index_fellowship_games_on_guest_id"
    t.index ["host_id"], name: "index_fellowship_games_on_host_id"
    t.index ["invitee_id"], name: "index_fellowship_games_on_invitee_id"
    t.index ["left_by_id"], name: "index_fellowship_games_on_left_by_id"
    t.index ["status", "expires_at"], name: "index_fellowship_games_on_status_and_expires_at"
  end

  create_table "follows", force: :cascade do |t|
    t.bigint "follower_id", null: false
    t.bigint "following_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["follower_id", "following_id"], name: "index_follows_on_follower_id_and_following_id", unique: true
    t.index ["follower_id"], name: "index_follows_on_follower_id"
    t.index ["following_id"], name: "index_follows_on_following_id"
  end

  create_table "friday_nights", force: :cascade do |t|
    t.date "night_on", null: false
    t.string "activity", default: "word_hunt", null: false
    t.boolean "skipped", default: false, null: false
    t.datetime "reminder_sent_at"
    t.datetime "live_sent_at"
    t.datetime "results_at"
    t.bigint "results_post_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["night_on"], name: "index_friday_nights_on_night_on", unique: true
  end

  create_table "game_attempts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "kind", default: 0, null: false
    t.integer "score", default: 0, null: false
    t.integer "max_score", default: 0, null: false
    t.integer "duration_ms"
    t.jsonb "details", default: {}, null: false
    t.datetime "played_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind"], name: "index_game_attempts_on_kind"
    t.index ["played_at"], name: "index_game_attempts_on_played_at"
    t.index ["user_id", "kind"], name: "index_game_attempts_on_user_id_and_kind"
    t.index ["user_id"], name: "index_game_attempts_on_user_id"
  end

  create_table "giving_gifts", force: :cascade do |t|
    t.integer "amount_minor", null: false
    t.string "currency", limit: 3, default: "USD", null: false
    t.integer "usd_cents"
    t.string "via", limit: 16, default: "other", null: false
    t.string "status", limit: 16, default: "reported", null: false
    t.integer "phase", default: 1, null: false
    t.string "name", limit: 80
    t.string "email"
    t.text "message"
    t.boolean "show_name", default: false, null: false
    t.date "received_on"
    t.datetime "confirmed_at"
    t.bigint "user_id"
    t.bigint "recorded_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["recorded_by_id"], name: "index_giving_gifts_on_recorded_by_id"
    t.index ["status", "phase"], name: "index_giving_gifts_on_status_and_phase"
    t.index ["user_id"], name: "index_giving_gifts_on_user_id"
  end

  create_table "golden_breaths", force: :cascade do |t|
    t.text "text", null: false
    t.string "author_name"
    t.string "reference"
    t.string "source_url"
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_golden_breaths_on_active"
    t.index ["position"], name: "index_golden_breaths_on_position"
  end

  create_table "gratitude_entries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "post_id"
    t.integer "year", null: false
    t.integer "day", null: false
    t.string "body", limit: 280, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id"], name: "index_gratitude_entries_on_post_id"
    t.index ["user_id", "year", "day"], name: "index_gratitude_entries_on_user_id_and_year_and_day", unique: true
    t.index ["user_id"], name: "index_gratitude_entries_on_user_id"
    t.index ["year", "day", "created_at"], name: "index_gratitude_entries_on_year_and_day_and_created_at"
  end

  create_table "indexing_pending_urls", force: :cascade do |t|
    t.string "url", null: false
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["url"], name: "index_indexing_pending_urls_on_url", unique: true
  end

  create_table "indexing_submissions", force: :cascade do |t|
    t.string "engine", null: false
    t.string "trigger", default: "auto", null: false
    t.integer "urls_count", default: 0, null: false
    t.jsonb "urls", default: [], null: false
    t.integer "status_code"
    t.text "response"
    t.datetime "submitted_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["engine", "submitted_at"], name: "index_indexing_submissions_on_engine_and_submitted_at"
    t.index ["submitted_at"], name: "index_indexing_submissions_on_submitted_at"
  end

  create_table "invitations", force: :cascade do |t|
    t.bigint "inviter_id", null: false
    t.bigint "invited_user_id"
    t.string "email", null: false
    t.string "token", null: false
    t.text "message"
    t.datetime "accepted_at"
    t.datetime "last_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_invitations_on_email"
    t.index ["invited_user_id"], name: "index_invitations_on_invited_user_id"
    t.index ["inviter_id", "email"], name: "index_invitations_on_inviter_id_and_email", unique: true
    t.index ["inviter_id"], name: "index_invitations_on_inviter_id"
    t.index ["token"], name: "index_invitations_on_token", unique: true
  end

  create_table "likes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "likeable_type", null: false
    t.bigint "likeable_id", null: false
    t.integer "reaction_type", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "reaction_emoji"
    t.index ["likeable_type", "likeable_id", "reaction_emoji"], name: "index_likes_on_likeable_and_emoji"
    t.index ["likeable_type", "likeable_id"], name: "index_likes_on_likeable"
    t.index ["reaction_type"], name: "index_likes_on_reaction_type"
    t.index ["user_id", "likeable_type", "likeable_id"], name: "index_likes_on_user_and_likeable", unique: true
    t.index ["user_id"], name: "index_likes_on_user_id"
  end

  create_table "live_checkins", force: :cascade do |t|
    t.bigint "live_event_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["live_event_id", "user_id"], name: "index_live_checkins_on_live_event_id_and_user_id", unique: true
    t.index ["live_event_id"], name: "index_live_checkins_on_live_event_id"
    t.index ["user_id"], name: "index_live_checkins_on_user_id"
  end

  create_table "live_events", force: :cascade do |t|
    t.string "title", null: false
    t.string "slug", null: false
    t.string "tagline"
    t.text "host_note"
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "youtube_video_id"
    t.string "youtube_channel_id"
    t.integer "cheers_count", default: 0, null: false
    t.index ["slug"], name: "index_live_events_on_slug", unique: true
    t.index ["starts_at", "ends_at"], name: "index_live_events_on_starts_at_and_ends_at"
  end

  create_table "live_updates", force: :cascade do |t|
    t.bigint "live_event_id", null: false
    t.bigint "user_id", null: false
    t.string "body", null: false
    t.string "kind", default: "update", null: false
    t.boolean "removed", default: false, null: false
    t.datetime "moderated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["live_event_id", "created_at"], name: "index_live_updates_on_live_event_id_and_created_at"
    t.index ["live_event_id"], name: "index_live_updates_on_live_event_id"
    t.index ["user_id"], name: "index_live_updates_on_user_id"
  end

  create_table "live_viewers", force: :cascade do |t|
    t.bigint "live_event_id", null: false
    t.string "token", null: false
    t.datetime "seen_at", null: false
    t.index ["live_event_id", "seen_at"], name: "index_live_viewers_on_live_event_id_and_seen_at"
    t.index ["live_event_id", "token"], name: "index_live_viewers_on_live_event_id_and_token", unique: true
  end

  create_table "mentions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "mentionable_type", null: false
    t.bigint "mentionable_id", null: false
    t.string "mentioned_by_type", null: false
    t.bigint "mentioned_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["mentionable_type", "mentionable_id"], name: "index_mentions_on_mentionable"
    t.index ["mentioned_by_type", "mentioned_by_id"], name: "index_mentions_on_mentioned_by"
    t.index ["user_id", "mentionable_type", "mentionable_id"], name: "index_mentions_on_user_and_mentionable"
    t.index ["user_id"], name: "index_mentions_on_user_id"
  end

  create_table "message_blocks", force: :cascade do |t|
    t.bigint "blocker_id", null: false
    t.bigint "blocked_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["blocked_id", "blocker_id"], name: "index_message_blocks_on_blocked_id_and_blocker_id"
    t.index ["blocked_id"], name: "index_message_blocks_on_blocked_id"
    t.index ["blocker_id", "blocked_id"], name: "index_message_blocks_on_blocker_id_and_blocked_id", unique: true
    t.index ["blocker_id"], name: "index_message_blocks_on_blocker_id"
  end

  create_table "messages", force: :cascade do |t|
    t.bigint "conversation_id", null: false
    t.bigint "sender_id", null: false
    t.text "body", null: false
    t.datetime "edited_at"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "likes_count", default: 0, null: false
    t.string "scripture_ref"
    t.datetime "removed_at"
    t.datetime "moderated_at"
    t.bigint "reply_to_id"
    t.boolean "forwarded", default: false, null: false
    t.boolean "quiet", default: false, null: false
    t.string "gif_url"
    t.integer "gif_width"
    t.integer "gif_height"
    t.string "gif_title"
    t.bigint "reel_id"
    t.bigint "status_id"
    t.jsonb "status_quote"
    t.index ["conversation_id", "created_at"], name: "index_messages_on_conversation_id_and_created_at"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["deleted_at"], name: "index_messages_on_deleted_at"
    t.index ["reel_id"], name: "index_messages_on_reel_id"
    t.index ["reply_to_id"], name: "index_messages_on_reply_to_id"
    t.index ["sender_id", "created_at"], name: "index_messages_on_sender_id_and_created_at"
    t.index ["sender_id"], name: "index_messages_on_sender_id"
    t.index ["status_id"], name: "index_messages_on_status_id"
  end

  create_table "moderation_logs", force: :cascade do |t|
    t.bigint "moderator_id"
    t.string "action", null: false
    t.string "target_type", null: false
    t.bigint "target_id", null: false
    t.text "notes"
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "ai_moderation_review_id"
    t.index ["action"], name: "index_moderation_logs_on_action"
    t.index ["ai_moderation_review_id"], name: "index_moderation_logs_on_ai_moderation_review_id"
    t.index ["created_at"], name: "index_moderation_logs_on_created_at"
    t.index ["moderator_id"], name: "index_moderation_logs_on_moderator_id"
    t.index ["target_type", "target_id"], name: "index_moderation_logs_on_target"
  end

  create_table "nearby_alerts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "subject_id"
    t.string "kind", default: "joined", null: false
    t.integer "people_count", default: 1, null: false
    t.string "city_name"
    t.string "field"
    t.integer "mutuals_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["subject_id"], name: "index_nearby_alerts_on_subject_id"
    t.index ["user_id", "created_at"], name: "index_nearby_alerts_on_user_id_and_created_at"
    t.index ["user_id", "subject_id"], name: "index_nearby_alerts_on_user_id_and_subject_id", unique: true, where: "(subject_id IS NOT NULL)"
    t.index ["user_id"], name: "index_nearby_alerts_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "actor_id"
    t.string "notifiable_type", null: false
    t.bigint "notifiable_id", null: false
    t.integer "notification_type", null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "quiet_held", limit: 2, default: 0, null: false
    t.index ["actor_id"], name: "index_notifications_on_actor_id"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable"
    t.index ["notification_type"], name: "index_notifications_on_notification_type"
    t.index ["user_id", "created_at"], name: "index_notifications_on_user_id_and_created_at"
    t.index ["user_id", "created_at"], name: "index_notifications_unread_by_user", order: { created_at: :desc }, where: "(read_at IS NULL)"
    t.index ["user_id", "read_at"], name: "index_notifications_on_user_id_and_read_at"
    t.index ["user_id"], name: "index_notifications_on_user_id"
    t.index ["user_id"], name: "index_notifications_quiet_held", where: "(quiet_held > 0)"
  end

  create_table "office_briefings", force: :cascade do |t|
    t.text "body", default: "", null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["updated_by_id"], name: "index_office_briefings_on_updated_by_id"
  end

  create_table "office_conversations", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", default: "New conversation", null: false
    t.boolean "thinking", default: false, null: false
    t.datetime "last_message_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "last_message_at"], name: "index_office_conversations_on_user_id_and_last_message_at"
    t.index ["user_id"], name: "index_office_conversations_on_user_id"
  end

  create_table "office_messages", force: :cascade do |t|
    t.bigint "office_conversation_id", null: false
    t.integer "role", default: 0, null: false
    t.text "content"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["office_conversation_id"], name: "index_office_messages_on_office_conversation_id"
  end

  create_table "outreach_invites", force: :cascade do |t|
    t.string "organisation_name", null: false
    t.string "contact_name"
    t.string "email"
    t.integer "kind", default: 0, null: false
    t.string "subject"
    t.text "body"
    t.integer "status", default: 0, null: false
    t.string "token", null: false
    t.bigint "sent_by_id"
    t.bigint "community_id"
    t.datetime "sent_at"
    t.datetime "clicked_at"
    t.string "failure"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "channel", default: 0, null: false
    t.boolean "founder_link", default: false, null: false
    t.integer "communities_count", default: 0, null: false
    t.index "lower((email)::text)", name: "index_outreach_invites_on_lower_email"
    t.index ["community_id"], name: "index_outreach_invites_on_community_id"
    t.index ["sent_by_id", "founder_link"], name: "index_outreach_invites_one_founder_link", unique: true, where: "founder_link"
    t.index ["sent_by_id"], name: "index_outreach_invites_on_sent_by_id"
    t.index ["sent_by_id"], name: "index_outreach_invites_one_member_link", unique: true, where: "(channel = 2)"
    t.index ["token"], name: "index_outreach_invites_on_token", unique: true
  end

  create_table "outreach_opt_outs", force: :cascade do |t|
    t.string "email", null: false
    t.bigint "outreach_invite_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_outreach_opt_outs_on_lower_email", unique: true
    t.index ["outreach_invite_id"], name: "index_outreach_opt_outs_on_outreach_invite_id"
  end

  create_table "page_claims", force: :cascade do |t|
    t.bigint "page_id", null: false
    t.bigint "prepared_by_id", null: false
    t.bigint "claimed_by_id"
    t.string "token", null: false
    t.string "leader_name", limit: 120
    t.boolean "keep_helper", default: true, null: false
    t.datetime "expires_at", null: false
    t.datetime "opened_at"
    t.datetime "claimed_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["claimed_by_id"], name: "index_page_claims_on_claimed_by_id"
    t.index ["page_id"], name: "index_page_claims_on_page_id"
    t.index ["prepared_by_id"], name: "index_page_claims_on_prepared_by_id"
    t.index ["token"], name: "index_page_claims_on_token", unique: true
  end

  create_table "page_follows", force: :cascade do |t|
    t.bigint "page_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["page_id", "created_at"], name: "index_page_follows_on_page_id_and_created_at"
    t.index ["page_id", "user_id"], name: "index_page_follows_on_page_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_page_follows_on_user_id"
  end

  create_table "page_memberships", force: :cascade do |t|
    t.bigint "page_id", null: false
    t.bigint "user_id", null: false
    t.integer "role", default: 2, null: false
    t.integer "status", default: 0, null: false
    t.bigint "invited_by_id"
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invited_by_id"], name: "index_page_memberships_on_invited_by_id"
    t.index ["page_id", "user_id"], name: "index_page_memberships_on_page_id_and_user_id", unique: true
    t.index ["page_id"], name: "index_page_memberships_on_page_id"
    t.index ["user_id", "status", "role"], name: "index_page_memberships_on_user_id_and_status_and_role"
    t.index ["user_id"], name: "index_page_memberships_on_user_id"
  end

  create_table "pages", force: :cascade do |t|
    t.string "name", limit: 80, null: false
    t.string "handle", limit: 30, null: false
    t.integer "category", default: 0, null: false
    t.string "tagline", limit: 160
    t.text "about"
    t.string "website", limit: 255
    t.string "email", limit: 255
    t.string "phone", limit: 40
    t.bigint "city_id"
    t.string "location", limit: 100
    t.integer "founded_year"
    t.string "size_range", limit: 20
    t.string "tradition", limit: 120
    t.text "service_times"
    t.datetime "verified_at"
    t.bigint "verified_by_id"
    t.integer "verification_status", default: 0, null: false
    t.text "verification_note"
    t.datetime "verification_requested_at"
    t.integer "status", default: 0, null: false
    t.datetime "suspended_at"
    t.integer "plan", default: 0, null: false
    t.integer "followers_count", default: 0, null: false
    t.bigint "created_by_id"
    t.tsvector "searchable"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "socials", default: {}, null: false
    t.datetime "welcomed_at"
    t.index "lower((handle)::text)", name: "index_pages_on_lower_handle", unique: true
    t.index ["city_id"], name: "index_pages_on_city_id"
    t.index ["created_by_id"], name: "index_pages_on_created_by_id"
    t.index ["searchable"], name: "index_pages_on_searchable", using: :gin
    t.index ["status", "category"], name: "index_pages_on_status_and_category"
    t.index ["verification_status"], name: "index_pages_verification_requested", where: "(verification_status = 1)"
    t.index ["verified_by_id"], name: "index_pages_on_verified_by_id"
  end

  create_table "pathway_progresses", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "pathway", null: false
    t.integer "stage", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "pathway", "stage"], name: "index_pathway_progresses_on_user_id_and_pathway_and_stage", unique: true
    t.index ["user_id"], name: "index_pathway_progresses_on_user_id"
  end

  create_table "portfolio_items", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", limit: 100, null: false
    t.string "summary", limit: 160
    t.text "description"
    t.string "category", limit: 40
    t.string "contribution", limit: 80
    t.string "link_url", limit: 500
    t.string "skills", default: [], null: false, array: true
    t.date "completed_on"
    t.integer "position", default: 0, null: false
    t.datetime "hidden_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "position"], name: "index_portfolio_items_on_user_id_and_position"
    t.index ["user_id"], name: "index_portfolio_items_on_user_id"
  end

  create_table "post_links", force: :cascade do |t|
    t.bigint "source_post_id", null: false
    t.bigint "target_post_id", null: false
    t.string "link_type", default: "related"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source_post_id", "target_post_id"], name: "index_post_links_on_source_post_id_and_target_post_id", unique: true
    t.index ["source_post_id"], name: "index_post_links_on_source_post_id"
    t.index ["target_post_id"], name: "index_post_links_on_target_post_id"
  end

  create_table "post_tags", force: :cascade do |t|
    t.bigint "post_id", null: false
    t.bigint "tag_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id", "tag_id"], name: "index_post_tags_on_post_id_and_tag_id", unique: true
    t.index ["post_id"], name: "index_post_tags_on_post_id"
    t.index ["tag_id"], name: "index_post_tags_on_tag_id"
  end

  create_table "posts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "room_id"
    t.string "title"
    t.string "slug", null: false
    t.integer "status", default: 0, null: false
    t.boolean "featured", default: false, null: false
    t.integer "views_count", default: 0, null: false
    t.integer "likes_count", default: 0, null: false
    t.integer "comments_count", default: 0, null: false
    t.datetime "published_at"
    t.datetime "scheduled_for"
    t.boolean "allow_comments", default: true, null: false
    t.boolean "anonymous", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "reshares_count", default: 0, null: false
    t.integer "kind", default: 0, null: false
    t.integer "prayer_status", default: 0, null: false
    t.integer "intercessions_count", default: 0, null: false
    t.datetime "prayer_answered_at"
    t.integer "moderation_status", default: 0, null: false
    t.string "moderation_blocked_reason", limit: 280
    t.integer "voice_duration_ms"
    t.bigint "quoted_post_id"
    t.jsonb "game_share"
    t.tsvector "searchable"
    t.bigint "series_id"
    t.integer "series_position"
    t.text "search_title"
    t.bigint "page_id"
    t.jsonb "reading_share"
    t.boolean "long_form", default: false, null: false
    t.boolean "first_breath", default: false, null: false
    t.boolean "card", default: false, null: false
    t.jsonb "milestone"
    t.integer "flair"
    t.index "\"left\"(search_title, 512)", name: "index_posts_search_title_exact", where: "((status = 1) AND (moderation_status = 0))"
    t.index ["featured"], name: "index_posts_on_featured"
    t.index ["flair"], name: "index_posts_on_flair", where: "(flair IS NOT NULL)"
    t.index ["kind"], name: "index_posts_on_kind"
    t.index ["moderation_status"], name: "index_posts_on_moderation_status"
    t.index ["page_id", "published_at"], name: "index_posts_on_page_id_and_published_at", where: "(page_id IS NOT NULL)"
    t.index ["prayer_status"], name: "index_posts_on_prayer_status"
    t.index ["published_at"], name: "index_posts_on_published_at"
    t.index ["published_at"], name: "index_posts_published_feed", order: :desc, where: "((status = 1) AND (moderation_status = 0))"
    t.index ["quoted_post_id"], name: "index_posts_on_quoted_post_id"
    t.index ["room_id", "status", "published_at"], name: "index_posts_on_room_id_and_status_and_published_at"
    t.index ["room_id"], name: "index_posts_on_room_id"
    t.index ["scheduled_for"], name: "index_posts_on_scheduled_for", where: "(scheduled_for IS NOT NULL)"
    t.index ["search_title"], name: "index_posts_search_title_trgm", opclass: :gin_trgm_ops, where: "((status = 1) AND (moderation_status = 0))", using: :gin
    t.index ["searchable"], name: "index_posts_search_live", where: "((status = 1) AND (moderation_status = 0))", using: :gin
    t.index ["series_id"], name: "index_posts_on_series_id"
    t.index ["slug"], name: "index_posts_on_slug", unique: true
    t.index ["status"], name: "index_posts_on_status"
    t.index ["user_id", "published_at"], name: "index_posts_published_by_user", order: { published_at: :desc }, where: "((status = 1) AND (moderation_status = 0))"
    t.index ["user_id", "status"], name: "index_posts_on_user_id_and_status"
    t.index ["user_id"], name: "index_posts_on_user_id"
  end

  create_table "prayer_intercessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "post_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id"], name: "index_prayer_intercessions_on_post_id"
    t.index ["user_id", "post_id"], name: "index_prayer_intercessions_on_user_id_and_post_id", unique: true
    t.index ["user_id"], name: "index_prayer_intercessions_on_user_id"
  end

  create_table "profile_view_totals", force: :cascade do |t|
    t.bigint "viewed_id", null: false
    t.date "viewed_on", null: false
    t.integer "views_count", default: 0, null: false
    t.index ["viewed_id", "viewed_on"], name: "index_profile_view_totals_on_viewed_id_and_viewed_on", unique: true
    t.index ["viewed_id"], name: "index_profile_view_totals_on_viewed_id"
  end

  create_table "profile_view_weeks", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.date "week_start", null: false
    t.integer "views_count", default: 0, null: false
    t.string "top_city", limit: 120
    t.integer "top_city_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "week_start"], name: "index_profile_view_weeks_on_user_id_and_week_start", unique: true
    t.index ["user_id"], name: "index_profile_view_weeks_on_user_id"
  end

  create_table "profile_views", force: :cascade do |t|
    t.bigint "viewed_id", null: false
    t.bigint "viewer_id"
    t.string "guest_key", limit: 64
    t.date "viewed_on", null: false
    t.string "source", limit: 20, default: "other", null: false
    t.boolean "anonymous", default: false, null: false
    t.string "viewer_city", limit: 120
    t.string "viewer_field", limit: 120
    t.string "viewer_company", limit: 160
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["viewed_id", "guest_key", "viewed_on"], name: "index_profile_views_guest_once_a_day", unique: true, where: "(guest_key IS NOT NULL)"
    t.index ["viewed_id", "viewed_on"], name: "index_profile_views_on_viewed_id_and_viewed_on"
    t.index ["viewed_id", "viewer_id", "viewed_on"], name: "index_profile_views_once_a_day", unique: true, where: "(viewer_id IS NOT NULL)"
    t.index ["viewed_id"], name: "index_profile_views_on_viewed_id"
    t.index ["viewer_id"], name: "index_profile_views_on_viewer_id"
  end

  create_table "profiles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.text "bio"
    t.string "location"
    t.string "faith_background"
    t.boolean "public_profile", default: true, null: false
    t.string "website"
    t.jsonb "social_links", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "headline", limit: 120
    t.string "skills", default: [], null: false, array: true
    t.integer "birth_month"
    t.integer "birth_day"
    t.integer "birth_year"
    t.boolean "show_birthday", default: true, null: false
    t.string "assembly", limit: 120
    t.string "assembly_key"
    t.string "city_key"
    t.string "industry", limit: 80
    t.string "open_to", default: [], null: false, array: true
    t.integer "open_to_visibility", default: 0, null: false
    t.string "card_style", limit: 20, default: "evergreen", null: false
    t.bigint "city_id"
    t.boolean "show_in_nearby", default: false, null: false
    t.integer "city_visibility", default: 0, null: false
    t.boolean "browse_privately", default: false, null: false
    t.string "card_layout", limit: 20, default: "film", null: false
    t.boolean "card_show_assembly", default: true, null: false
    t.string "country_code", limit: 2
    t.datetime "country_prompt_hidden_until"
    t.string "signin_country", limit: 2
    t.string "avatar_shape"
    t.datetime "city_prompt_hidden_until"
    t.index ["assembly_key"], name: "index_profiles_on_assembly_key"
    t.index ["birth_month", "birth_day"], name: "index_profiles_on_birth_month_and_birth_day"
    t.index ["city_id"], name: "index_profiles_on_city_id"
    t.index ["city_key"], name: "index_profiles_on_city_key"
    t.index ["country_code"], name: "index_profiles_on_country_code"
    t.index ["industry"], name: "index_profiles_on_industry"
    t.index ["show_in_nearby"], name: "index_profiles_on_show_in_nearby", where: "show_in_nearby"
    t.index ["signin_country"], name: "index_profiles_on_signin_country"
    t.index ["skills"], name: "index_profiles_on_skills", using: :gin
    t.index ["user_id"], name: "index_profiles_on_user_id", unique: true
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "endpoint", limit: 1024, null: false
    t.string "p256dh_key", null: false
    t.string "auth_key", null: false
    t.string "user_agent"
    t.datetime "last_pushed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "quiz_duels", force: :cascade do |t|
    t.bigint "host_id", null: false
    t.bigint "guest_id"
    t.bigint "invitee_id"
    t.integer "status", default: 0, null: false
    t.string "theme"
    t.string "difficulty"
    t.bigint "question_ids", default: [], null: false, array: true
    t.jsonb "answers", default: [], null: false
    t.integer "turn_index", default: 0, null: false
    t.integer "host_score", default: 0, null: false
    t.integer "guest_score", default: 0, null: false
    t.bigint "winner_id"
    t.bigint "rematch_id"
    t.datetime "turn_started_at"
    t.datetime "expires_at", null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "left_by_id"
    t.string "game", default: "bible_quiz", null: false
    t.jsonb "round", default: [], null: false
    t.index ["guest_id"], name: "index_quiz_duels_on_guest_id"
    t.index ["host_id"], name: "index_quiz_duels_on_host_id"
    t.index ["invitee_id"], name: "index_quiz_duels_on_invitee_id"
    t.index ["left_by_id"], name: "index_quiz_duels_on_left_by_id"
    t.index ["status", "expires_at"], name: "index_quiz_duels_on_status_and_expires_at"
    t.index ["winner_id"], name: "index_quiz_duels_on_winner_id"
  end

  create_table "recent_searches", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "query", limit: 120, null: false
    t.datetime "searched_at", null: false
    t.index ["user_id", "query"], name: "index_recent_searches_on_user_id_and_query", unique: true
    t.index ["user_id", "searched_at"], name: "index_recent_searches_on_user_id_and_searched_at"
  end

  create_table "reel_comment_likes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "reel_comment_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reel_comment_id"], name: "index_reel_comment_likes_on_reel_comment_id"
    t.index ["user_id", "reel_comment_id"], name: "index_reel_comment_likes_on_user_id_and_reel_comment_id", unique: true
    t.index ["user_id"], name: "index_reel_comment_likes_on_user_id"
  end

  create_table "reel_comments", force: :cascade do |t|
    t.bigint "reel_id", null: false
    t.bigint "user_id", null: false
    t.string "body", limit: 500, null: false
    t.datetime "removed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "parent_id"
    t.integer "likes_count", default: 0, null: false
    t.integer "replies_count", default: 0, null: false
    t.index ["parent_id"], name: "index_reel_comments_on_parent_id"
    t.index ["reel_id", "created_at"], name: "index_reel_comments_on_reel_id_and_created_at"
    t.index ["reel_id"], name: "index_reel_comments_on_reel_id"
    t.index ["user_id"], name: "index_reel_comments_on_user_id"
  end

  create_table "reel_likes", force: :cascade do |t|
    t.bigint "reel_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reel_id", "user_id"], name: "index_reel_likes_on_reel_id_and_user_id", unique: true
    t.index ["reel_id"], name: "index_reel_likes_on_reel_id"
    t.index ["user_id"], name: "index_reel_likes_on_user_id"
  end

  create_table "reel_saves", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "reel_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reel_id"], name: "index_reel_saves_on_reel_id"
    t.index ["user_id", "reel_id"], name: "index_reel_saves_on_user_id_and_reel_id", unique: true
    t.index ["user_id"], name: "index_reel_saves_on_user_id"
  end

  create_table "reels", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "caption", limit: 300
    t.integer "state", default: 0, null: false
    t.integer "moderation_status", default: 0, null: false
    t.integer "duration_ms"
    t.integer "width"
    t.integer "height"
    t.boolean "sample", default: false, null: false
    t.integer "likes_count", default: 0, null: false
    t.integer "views_count", default: 0, null: false
    t.string "failure_reason"
    t.datetime "removed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "comments_count", default: 0, null: false
    t.index ["state", "moderation_status", "created_at"], name: "index_reels_on_state_and_moderation_status_and_created_at"
    t.index ["user_id"], name: "index_reels_on_user_id"
  end

  create_table "reports", force: :cascade do |t|
    t.bigint "reporter_id", null: false
    t.string "reportable_type", null: false
    t.bigint "reportable_id", null: false
    t.text "reason", null: false
    t.integer "status", default: 0, null: false
    t.bigint "reviewed_by_id"
    t.datetime "reviewed_at"
    t.text "resolution_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reportable_type", "reportable_id", "status"], name: "index_reports_on_reportable_type_and_reportable_id_and_status"
    t.index ["reportable_type", "reportable_id"], name: "index_reports_on_reportable"
    t.index ["reporter_id"], name: "index_reports_on_reporter_id"
    t.index ["reviewed_by_id"], name: "index_reports_on_reviewed_by_id"
    t.index ["status"], name: "index_reports_on_status"
  end

  create_table "reshares", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "post_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "thought"
    t.index ["created_at"], name: "index_reshares_on_created_at"
    t.index ["post_id"], name: "index_reshares_on_post_id"
    t.index ["user_id", "created_at"], name: "index_reshares_on_user_id_and_created_at"
    t.index ["user_id", "post_id"], name: "index_reshares_on_user_id_and_post_id", unique: true
    t.index ["user_id"], name: "index_reshares_on_user_id"
  end

  create_table "resource_categories", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.string "icon"
    t.string "slug", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["position"], name: "index_resource_categories_on_position"
    t.index ["slug"], name: "index_resource_categories_on_slug", unique: true
  end

  create_table "resources", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "resource_category_id", null: false
    t.string "title", null: false
    t.text "description"
    t.integer "resource_type", default: 0, null: false
    t.string "url"
    t.string "slug", null: false
    t.boolean "approved", default: false, null: false
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.integer "views_count", default: 0, null: false
    t.integer "downloads_count", default: 0, null: false
    t.boolean "featured", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approved", "created_at"], name: "index_resources_on_approved_and_created_at"
    t.index ["approved"], name: "index_resources_on_approved"
    t.index ["approved_by_id"], name: "index_resources_on_approved_by_id"
    t.index ["featured"], name: "index_resources_on_featured"
    t.index ["resource_category_id"], name: "index_resources_on_resource_category_id"
    t.index ["resource_type"], name: "index_resources_on_resource_type"
    t.index ["slug"], name: "index_resources_on_slug", unique: true
    t.index ["user_id"], name: "index_resources_on_user_id"
  end

  create_table "room_champions", force: :cascade do |t|
    t.bigint "room_id", null: false
    t.bigint "user_id", null: false
    t.bigint "chosen_by_id"
    t.date "month", null: false
    t.string "note", limit: 80
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chosen_by_id"], name: "index_room_champions_on_chosen_by_id"
    t.index ["room_id", "month", "user_id"], name: "index_room_champions_on_room_id_and_month_and_user_id", unique: true
    t.index ["room_id"], name: "index_room_champions_on_room_id"
    t.index ["user_id"], name: "index_room_champions_on_user_id"
  end

  create_table "room_idea_votes", force: :cascade do |t|
    t.bigint "room_idea_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["room_idea_id", "user_id"], name: "index_room_idea_votes_on_room_idea_id_and_user_id", unique: true
    t.index ["room_idea_id"], name: "index_room_idea_votes_on_room_idea_id"
    t.index ["user_id"], name: "index_room_idea_votes_on_user_id"
  end

  create_table "room_ideas", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", limit: 60, null: false
    t.string "description", limit: 240
    t.integer "status", default: 0, null: false
    t.integer "votes_count", default: 0, null: false
    t.bigint "room_id"
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decided_by_id"], name: "index_room_ideas_on_decided_by_id"
    t.index ["room_id"], name: "index_room_ideas_on_room_id"
    t.index ["status", "votes_count"], name: "index_room_ideas_on_status_and_votes_count"
    t.index ["user_id"], name: "index_room_ideas_on_user_id"
  end

  create_table "room_live_joins", force: :cascade do |t|
    t.bigint "room_live_session_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["room_live_session_id", "user_id"], name: "index_room_live_joins_on_room_live_session_id_and_user_id", unique: true
    t.index ["room_live_session_id"], name: "index_room_live_joins_on_room_live_session_id"
    t.index ["user_id"], name: "index_room_live_joins_on_user_id"
  end

  create_table "room_live_sessions", force: :cascade do |t|
    t.bigint "room_id", null: false
    t.bigint "started_by_id"
    t.string "title", limit: 80, null: false
    t.string "link", limit: 500
    t.datetime "ends_at", null: false
    t.integer "joins_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ends_at"], name: "index_room_live_sessions_on_ends_at"
    t.index ["room_id"], name: "index_room_live_sessions_on_room_id"
    t.index ["started_by_id"], name: "index_room_live_sessions_on_started_by_id"
  end

  create_table "room_memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "room_id", null: false
    t.integer "role", default: 0, null: false
    t.boolean "notifications_enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["role"], name: "index_room_memberships_on_role"
    t.index ["room_id"], name: "index_room_memberships_on_room_id"
    t.index ["user_id", "room_id"], name: "index_room_memberships_on_user_id_and_room_id", unique: true
    t.index ["user_id"], name: "index_room_memberships_on_user_id"
  end

  create_table "rooms", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.string "slug", null: false
    t.integer "room_type", default: 0, null: false
    t.boolean "is_public", default: true, null: false
    t.text "rules"
    t.string "icon"
    t.string "color"
    t.integer "posts_count", default: 0, null: false
    t.integer "members_count", default: 0, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["is_public"], name: "index_rooms_on_is_public"
    t.index ["position"], name: "index_rooms_on_position"
    t.index ["room_type"], name: "index_rooms_on_room_type"
    t.index ["slug"], name: "index_rooms_on_slug", unique: true
  end

  create_table "scheduled_messages", force: :cascade do |t|
    t.bigint "conversation_id", null: false
    t.bigint "sender_id", null: false
    t.text "body", null: false
    t.datetime "send_at", null: false
    t.integer "status", default: 0, null: false
    t.bigint "message_id"
    t.string "failure_reason"
    t.datetime "sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id"], name: "index_scheduled_messages_on_conversation_id"
    t.index ["message_id"], name: "index_scheduled_messages_on_message_id"
    t.index ["send_at"], name: "index_scheduled_messages_due", where: "(status = 0)"
    t.index ["sender_id", "status"], name: "index_scheduled_messages_on_sender_id_and_status"
    t.index ["sender_id"], name: "index_scheduled_messages_on_sender_id"
  end

  create_table "scripture_citations", force: :cascade do |t|
    t.bigint "post_id", null: false
    t.integer "book", limit: 2, null: false
    t.integer "chapter", limit: 2, null: false
    t.integer "verse_start", limit: 2
    t.integer "verse_end", limit: 2
    t.datetime "created_at", null: false
    t.index ["book", "chapter", "verse_start"], name: "index_scripture_citations_on_location"
    t.index ["post_id"], name: "index_scripture_citations_on_post_id"
  end

  create_table "scripture_cross_references", force: :cascade do |t|
    t.integer "book", limit: 2, null: false
    t.integer "chapter", limit: 2, null: false
    t.integer "verse", limit: 2, null: false
    t.integer "to_book", limit: 2, null: false
    t.integer "to_chapter", limit: 2, null: false
    t.integer "to_verse", limit: 2, null: false
    t.integer "to_chapter_end", limit: 2
    t.integer "to_verse_end", limit: 2
    t.integer "votes", default: 0, null: false
    t.index ["book", "chapter", "verse"], name: "index_scripture_xrefs_on_location"
  end

  create_table "scripture_insights", force: :cascade do |t|
    t.string "reference", limit: 80, null: false
    t.string "slug", limit: 80, null: false
    t.string "summary", limit: 320
    t.text "explanation", null: false
    t.text "context", null: false
    t.jsonb "questions", default: [], null: false
    t.string "model", limit: 80
    t.datetime "generated_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_scripture_insights_on_slug", unique: true
  end

  create_table "scripture_verses", force: :cascade do |t|
    t.string "translation", limit: 8, null: false
    t.integer "book", limit: 2, null: false
    t.integer "chapter", limit: 2, null: false
    t.integer "verse", limit: 2, null: false
    t.text "text", null: false
    t.index "to_tsvector('english'::regconfig, text)", name: "index_scripture_verses_kjv_search", where: "((translation)::text = 'kjv'::text)", using: :gin
    t.index "to_tsvector('english'::regconfig, text)", name: "index_scripture_verses_text_search", using: :gin
    t.index ["book", "chapter", "verse", "translation"], name: "index_scripture_verses_on_location", unique: true
  end

  create_table "search_console_reports", force: :cascade do |t|
    t.string "kind", null: false
    t.jsonb "data", default: {}, null: false
    t.text "error"
    t.datetime "fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind"], name: "index_search_console_reports_on_kind", unique: true
  end

  create_table "search_queries", force: :cascade do |t|
    t.bigint "user_id"
    t.string "query", limit: 120, null: false
    t.string "tab", limit: 20, default: "top", null: false
    t.integer "results_count", default: 0, null: false
    t.boolean "filtered", default: false, null: false
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_search_queries_on_created_at"
    t.index ["query", "created_at"], name: "index_search_queries_on_query_and_created_at"
  end

  create_table "search_terms", primary_key: "term", id: { type: :string, limit: 40 }, force: :cascade do |t|
    t.integer "ndoc", default: 0, null: false
    t.index ["term"], name: "index_search_terms_trgm", opclass: :gin_trgm_ops, using: :gin
  end

  create_table "security_codes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "purpose", null: false
    t.string "email", null: false
    t.string "code_digest", null: false
    t.string "link_digest"
    t.integer "attempts", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.string "ip"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ip", "created_at"], name: "index_security_codes_on_ip_and_created_at"
    t.index ["link_digest"], name: "index_security_codes_on_link_digest", unique: true
    t.index ["user_id", "purpose", "created_at"], name: "index_security_codes_on_user_id_and_purpose_and_created_at"
    t.index ["user_id"], name: "index_security_codes_on_user_id"
  end

  create_table "security_events", force: :cascade do |t|
    t.bigint "user_id"
    t.bigint "actor_id"
    t.string "kind", null: false
    t.string "ip"
    t.string "device_name"
    t.string "location"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["actor_id"], name: "index_security_events_on_actor_id"
    t.index ["kind", "ip", "created_at"], name: "index_security_events_on_kind_and_ip_and_created_at"
    t.index ["user_id", "created_at"], name: "index_security_events_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_security_events_on_user_id"
  end

  create_table "seed_events", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.integer "points", null: false
    t.string "source_type", null: false
    t.bigint "source_id", null: false
    t.bigint "post_id"
    t.bigint "comment_id"
    t.bigint "actor_id"
    t.bigint "room_id"
    t.boolean "anonymous", default: false, null: false
    t.date "created_on", null: false
    t.datetime "created_at", null: false
    t.index ["comment_id"], name: "index_seed_events_on_comment_id"
    t.index ["created_on", "user_id"], name: "index_seed_events_on_created_on_and_user_id"
    t.index ["post_id"], name: "index_seed_events_on_post_id"
    t.index ["room_id", "created_on"], name: "index_seed_events_on_room_id_and_created_on"
    t.index ["source_type", "source_id"], name: "index_seed_events_on_source_type_and_source_id"
    t.index ["user_id", "kind", "created_on"], name: "index_seed_events_on_user_id_and_kind_and_created_on"
    t.index ["user_id", "kind", "source_type", "source_id"], name: "index_seed_events_uniqueness", unique: true
  end

  create_table "seed_rank_ups", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "rank_index", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "rank_index"], name: "index_seed_rank_ups_on_user_id_and_rank_index", unique: true
  end

  create_table "seo_settings", force: :cascade do |t|
    t.string "key", null: false
    t.text "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_seo_settings_on_key", unique: true
  end

  create_table "series", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "title", null: false
    t.string "slug", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_series_on_slug", unique: true
    t.index ["user_id"], name: "index_series_on_user_id"
  end

  create_table "series_follows", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "series_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["series_id"], name: "index_series_follows_on_series_id"
    t.index ["user_id", "series_id"], name: "index_series_follows_on_user_id_and_series_id", unique: true
  end

  create_table "share_trailers", force: :cascade do |t|
    t.bigint "post_id", null: false
    t.bigint "user_id", null: false
    t.text "body", null: false
    t.string "model"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["post_id"], name: "index_share_trailers_on_post_id"
    t.index ["user_id", "post_id"], name: "index_share_trailers_on_user_id_and_post_id"
    t.index ["user_id"], name: "index_share_trailers_on_user_id"
  end

  create_table "site_settings", force: :cascade do |t|
    t.string "key", null: false
    t.text "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_site_settings_on_key", unique: true
  end

  create_table "skill_endorsements", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "endorser_id", null: false
    t.string "skill", limit: 40, null: false
    t.string "skill_key", limit: 40, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endorser_id"], name: "index_skill_endorsements_on_endorser_id"
    t.index ["user_id", "endorser_id", "skill_key"], name: "index_endorsements_unique", unique: true
    t.index ["user_id", "skill_key"], name: "index_skill_endorsements_on_user_id_and_skill_key"
    t.index ["user_id"], name: "index_skill_endorsements_on_user_id"
  end

  create_table "status_mutes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "muted_id", null: false
    t.datetime "created_at", null: false
    t.index ["muted_id"], name: "index_status_mutes_on_muted_id"
    t.index ["user_id", "muted_id"], name: "index_status_mutes_on_user_id_and_muted_id", unique: true
  end

  create_table "status_reactions", force: :cascade do |t|
    t.bigint "status_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status_id", "user_id"], name: "index_status_reactions_on_status_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_status_reactions_on_user_id"
  end

  create_table "status_views", force: :cascade do |t|
    t.bigint "status_id", null: false
    t.bigint "viewer_id", null: false
    t.datetime "created_at", null: false
    t.index ["status_id", "viewer_id"], name: "index_status_views_on_status_id_and_viewer_id", unique: true
    t.index ["viewer_id"], name: "index_status_views_on_viewer_id"
  end

  create_table "statuses", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "kind", default: 0, null: false
    t.text "body"
    t.string "background"
    t.string "font"
    t.string "card"
    t.integer "audience", default: 0, null: false
    t.bigint "community_id"
    t.datetime "expires_at", null: false
    t.datetime "removed_at"
    t.bigint "removed_by_id"
    t.integer "moderation_status", default: 0, null: false
    t.datetime "moderated_at"
    t.integer "image_width"
    t.integer "image_height"
    t.text "placeholder"
    t.integer "views_count", default: 0, null: false
    t.integer "reactions_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "soundtrack_key"
    t.integer "soundtrack_start"
    t.string "song_url"
    t.string "song_title"
    t.string "song_artist"
    t.string "shareable_type"
    t.bigint "shareable_id"
    t.string "song_youtube_id"
    t.integer "song_start"
    t.bigint "reshared_from_id"
    t.bigint "reshare_of_id"
    t.index ["community_id"], name: "index_statuses_on_community_id"
    t.index ["expires_at"], name: "index_statuses_on_expires_at"
    t.index ["reshare_of_id"], name: "index_statuses_on_reshare_of_id"
    t.index ["reshared_from_id"], name: "index_statuses_on_reshared_from_id"
    t.index ["shareable_type", "shareable_id"], name: "index_statuses_on_shareable"
    t.index ["user_id", "expires_at"], name: "index_statuses_on_user_id_and_expires_at"
  end

  create_table "suggestion_dismissals", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "dismissed_user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dismissed_user_id"], name: "index_suggestion_dismissals_on_dismissed_user_id"
    t.index ["user_id", "dismissed_user_id"], name: "index_suggestion_dismissals_on_user_id_and_dismissed_user_id", unique: true
    t.index ["user_id"], name: "index_suggestion_dismissals_on_user_id"
  end

  create_table "tags", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "usage_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_tags_on_name", unique: true
    t.index ["slug"], name: "index_tags_on_slug", unique: true
    t.index ["usage_count"], name: "index_tags_on_usage_count"
  end

  create_table "testimonials", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.text "body", null: false
    t.string "byline", limit: 80
    t.integer "status", default: 0, null: false
    t.datetime "approved_at"
    t.boolean "featured", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status", "featured", "approved_at"], name: "index_testimonials_on_status_and_featured_and_approved_at"
    t.index ["user_id"], name: "index_testimonials_on_user_id", unique: true
  end

  create_table "together_days", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "year", null: false
    t.integer "day", null: false
    t.string "how", limit: 10, default: "auto", null: false
    t.datetime "done_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "year", "day"], name: "index_together_days_on_user_id_and_year_and_day", unique: true
    t.index ["year", "day"], name: "index_together_days_on_year_and_day"
  end

  create_table "user_badges", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "slug", null: false
    t.datetime "awarded_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "slug"], name: "index_user_badges_on_user_id_and_slug", unique: true
    t.index ["user_id"], name: "index_user_badges_on_user_id"
  end

  create_table "user_devices", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "device_digest", null: false
    t.string "session_digest"
    t.string "name", null: false
    t.string "platform", default: "web", null: false
    t.string "user_agent"
    t.string "ip"
    t.string "location"
    t.datetime "verified_at"
    t.datetime "trusted_until"
    t.datetime "signed_in_at"
    t.datetime "last_active_at"
    t.datetime "signed_out_at"
    t.string "push_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["session_digest"], name: "index_user_devices_on_session_digest", unique: true
    t.index ["user_id", "device_digest"], name: "index_user_devices_on_user_id_and_device_digest", unique: true
    t.index ["user_id"], name: "index_user_devices_on_user_id"
  end

  create_table "user_languages", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", limit: 60, null: false
    t.integer "proficiency", default: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "user_id, lower((name)::text)", name: "index_user_languages_on_user_and_name", unique: true
    t.index ["user_id"], name: "index_user_languages_on_user_id"
  end

  create_table "user_reading_plans", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "plan_slug", null: false
    t.integer "current_day", default: 1, null: false
    t.date "started_on"
    t.date "last_completed_on"
    t.boolean "completed", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "plan_slug"], name: "index_user_reading_plans_on_user_id_and_plan_slug", unique: true
    t.index ["user_id"], name: "index_user_reading_plans_on_user_id"
  end

  create_table "user_risk_profiles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "risk_level", default: 0, null: false
    t.float "risk_score", default: 0.0, null: false
    t.integer "flagged_reviews_count", default: 0, null: false
    t.integer "confirmed_violations_count", default: 0, null: false
    t.integer "dismissed_flags_count", default: 0, null: false
    t.datetime "last_flagged_at"
    t.datetime "last_action_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["last_flagged_at"], name: "index_user_risk_profiles_on_last_flagged_at"
    t.index ["risk_level"], name: "index_user_risk_profiles_on_risk_level"
    t.index ["user_id"], name: "index_user_risk_profiles_on_user_id", unique: true
  end

  create_table "user_seen_quiz_questions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "bible_quiz_question_id", null: false
    t.datetime "last_seen_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bible_quiz_question_id"], name: "idx_seen_quiz_q"
    t.index ["user_id", "bible_quiz_question_id"], name: "idx_seen_user_q", unique: true
    t.index ["user_id", "last_seen_at"], name: "idx_seen_user_recent"
    t.index ["user_id"], name: "index_user_seen_quiz_questions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.string "username", null: false
    t.integer "role", default: 0, null: false
    t.datetime "verified_at"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "dark_mode", default: false, null: false
    t.boolean "email_notifications_enabled", default: true, null: false
    t.string "provider"
    t.string "uid"
    t.datetime "last_seen_at"
    t.integer "current_breath_streak", default: 0, null: false
    t.integer "longest_breath_streak", default: 0, null: false
    t.date "streak_updated_on"
    t.string "accent_color", limit: 16, default: "mint", null: false
    t.bigint "seen_release_id"
    t.string "dismissed_cards", default: [], null: false, array: true
    t.boolean "background_rain", default: false, null: false
    t.string "hidden_bots", default: [], null: false, array: true
    t.string "android_app_version"
    t.boolean "show_online_status", default: true, null: false
    t.datetime "welcomed_at"
    t.datetime "onboarding_dismissed_at"
    t.datetime "onboarding_completed_at"
    t.datetime "tour_completed_at"
    t.string "apple_refresh_token"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.datetime "password_chosen_at"
    t.datetime "feed_seen_at"
    t.integer "seeds_total", default: 0, null: false
    t.integer "seeds_rank_reached", default: 0, null: false
    t.integer "seeds_rank_seen", default: 0, null: false
    t.bigint "invited_by_id"
    t.datetime "email_verified_at"
    t.text "otp_secret_ciphertext"
    t.datetime "otp_enabled_at"
    t.bigint "otp_last_used_step"
    t.string "otp_recovery_digests", default: [], null: false, array: true
    t.datetime "sessions_reset_at"
    t.boolean "contact_privacy_notice_pending", default: false, null: false
    t.boolean "email_messages_enabled", default: true, null: false
    t.boolean "welcome_team", default: false, null: false
    t.string "feed_categories", default: [], null: false, array: true
    t.boolean "status_replies_allowed", default: true, null: false
    t.string "community_theme", limit: 16, default: "evergreen", null: false
    t.string "community_text_size", limit: 8, default: "standard", null: false
    t.boolean "staff", default: false, null: false
    t.string "staff_title", limit: 40
    t.boolean "status_reshares_allowed", default: true, null: false
    t.string "staff_areas", default: [], null: false, array: true
    t.string "time_zone", limit: 64
    t.boolean "time_zone_auto", default: true, null: false
    t.integer "local_time_visibility", default: 1, null: false
    t.boolean "lively_motion", default: false, null: false
    t.boolean "quiet_hours_enabled", default: true, null: false
    t.integer "quiet_hours_start", limit: 2, default: 22, null: false
    t.integer "quiet_hours_end", limit: 2, default: 7, null: false
    t.index ["accent_color"], name: "index_users_on_accent_color"
    t.index ["android_app_version"], name: "index_users_on_android_app_version"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["id"], name: "index_users_inactive", where: "(NOT active)"
    t.index ["invited_by_id"], name: "index_users_on_invited_by_id"
    t.index ["last_seen_at"], name: "index_users_on_last_seen_at"
    t.index ["provider", "uid"], name: "index_users_on_provider_and_uid", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["role"], name: "index_users_on_role"
    t.index ["seeds_total"], name: "index_users_on_seeds_total"
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
    t.index ["username"], name: "index_users_on_username", unique: true
    t.index ["username"], name: "index_users_on_username_trgm", opclass: :gin_trgm_ops, using: :gin
  end

  create_table "win_back_nudges", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.date "sent_on", null: false
    t.jsonb "items", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "tier", default: "missed", null: false
    t.index ["user_id", "sent_on"], name: "index_win_back_nudges_on_user_id_and_sent_on", unique: true
    t.index ["user_id"], name: "index_win_back_nudges_on_user_id"
  end

  create_table "word_hunt_finds", force: :cascade do |t|
    t.bigint "word_hunt_id", null: false
    t.bigint "user_id", null: false
    t.string "word", null: false
    t.jsonb "cells", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_word_hunt_finds_on_user_id"
    t.index ["word_hunt_id", "word"], name: "index_word_hunt_finds_on_word_hunt_id_and_word", unique: true
    t.index ["word_hunt_id"], name: "index_word_hunt_finds_on_word_hunt_id"
  end

  create_table "word_hunts", force: :cascade do |t|
    t.string "title", null: false
    t.integer "size", null: false
    t.text "grid", null: false
    t.jsonb "words", default: [], null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "quiz_duel_id"
    t.index ["quiz_duel_id"], name: "index_word_hunts_on_quiz_duel_id", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ai_moderation_reviews", "users"
  add_foreign_key "ambassador_applications", "users", on_delete: :nullify
  add_foreign_key "announcements", "users"
  add_foreign_key "api_tokens", "pages", on_delete: :nullify
  add_foreign_key "api_tokens", "users", on_delete: :cascade
  add_foreign_key "bible_habits", "users", on_delete: :cascade
  add_foreign_key "bible_reading_days", "users", on_delete: :cascade
  add_foreign_key "bookmarks", "posts"
  add_foreign_key "bookmarks", "users"
  add_foreign_key "bot_items", "bot_sources"
  add_foreign_key "brethren_cards", "users"
  add_foreign_key "brethren_pack_members", "brethren_packs"
  add_foreign_key "brethren_pack_members", "users"
  add_foreign_key "brethren_packs", "users"
  add_foreign_key "broadcasts", "users", column: "sender_id"
  add_foreign_key "brotherly_uses", "users", on_delete: :cascade
  add_foreign_key "card_events", "users", column: "owner_id", on_delete: :cascade
  add_foreign_key "card_events", "users", column: "viewer_id", on_delete: :nullify
  add_foreign_key "celebrations", "posts", on_delete: :nullify
  add_foreign_key "certifications", "users"
  add_foreign_key "chapter_notes", "users", on_delete: :cascade
  add_foreign_key "city_changes", "cities", column: "from_city_id", on_delete: :nullify
  add_foreign_key "city_changes", "cities", column: "to_city_id", on_delete: :nullify
  add_foreign_key "city_changes", "users", on_delete: :cascade
  add_foreign_key "close_friendships", "users", column: "friend_id", on_delete: :cascade
  add_foreign_key "close_friendships", "users", on_delete: :cascade
  add_foreign_key "comments", "comments", column: "parent_comment_id"
  add_foreign_key "comments", "posts"
  add_foreign_key "comments", "users"
  add_foreign_key "communities", "communities", column: "parent_id"
  add_foreign_key "communities", "users", column: "owner_id"
  add_foreign_key "community_acks", "community_breaths"
  add_foreign_key "community_acks", "users"
  add_foreign_key "community_asks", "communities"
  add_foreign_key "community_asks", "users"
  add_foreign_key "community_breaths", "communities"
  add_foreign_key "community_breaths", "community_channels", column: "channel_id", on_delete: :nullify
  add_foreign_key "community_breaths", "users"
  add_foreign_key "community_channel_members", "community_channels"
  add_foreign_key "community_channel_members", "users"
  add_foreign_key "community_channels", "communities"
  add_foreign_key "community_checkins", "communities"
  add_foreign_key "community_checkins", "users"
  add_foreign_key "community_email_invites", "communities"
  add_foreign_key "community_email_invites", "users", column: "inviter_id"
  add_foreign_key "community_event_rsvps", "community_events"
  add_foreign_key "community_event_rsvps", "users"
  add_foreign_key "community_event_slots", "community_events"
  add_foreign_key "community_event_slots", "users"
  add_foreign_key "community_events", "communities"
  add_foreign_key "community_events", "users"
  add_foreign_key "community_join_requests", "communities"
  add_foreign_key "community_join_requests", "users"
  add_foreign_key "community_memberships", "communities"
  add_foreign_key "community_memberships", "users"
  add_foreign_key "community_poll_options", "community_polls"
  add_foreign_key "community_poll_votes", "community_poll_options"
  add_foreign_key "community_poll_votes", "community_polls"
  add_foreign_key "community_poll_votes", "users"
  add_foreign_key "community_polls", "community_breaths"
  add_foreign_key "community_prayer_amens", "community_prayers"
  add_foreign_key "community_prayer_amens", "users"
  add_foreign_key "community_prayers", "communities"
  add_foreign_key "community_prayers", "users"
  add_foreign_key "community_reactions", "users"
  add_foreign_key "community_replies", "community_breaths"
  add_foreign_key "community_replies", "users"
  add_foreign_key "community_saves", "community_breaths"
  add_foreign_key "community_saves", "users"
  add_foreign_key "connection_requests", "users", column: "receiver_id"
  add_foreign_key "connection_requests", "users", column: "sender_id"
  add_foreign_key "contact_shares", "users", column: "owner_id", on_delete: :cascade
  add_foreign_key "contact_shares", "users", column: "viewer_id", on_delete: :cascade
  add_foreign_key "conversation_participants", "conversations"
  add_foreign_key "conversation_participants", "users"
  add_foreign_key "donations", "users", on_delete: :nullify
  add_foreign_key "educations", "users"
  add_foreign_key "experiences", "pages", on_delete: :nullify
  add_foreign_key "experiences", "users"
  add_foreign_key "feedback_campaigns", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "feedback_responses", "feedback_campaigns", on_delete: :cascade
  add_foreign_key "feedback_responses", "users", on_delete: :cascade
  add_foreign_key "fellowship_games", "users", column: "guest_id", on_delete: :nullify
  add_foreign_key "fellowship_games", "users", column: "host_id", on_delete: :cascade
  add_foreign_key "fellowship_games", "users", column: "invitee_id", on_delete: :nullify
  add_foreign_key "fellowship_games", "users", column: "left_by_id", on_delete: :nullify
  add_foreign_key "follows", "users", column: "follower_id"
  add_foreign_key "follows", "users", column: "following_id"
  add_foreign_key "game_attempts", "users"
  add_foreign_key "giving_gifts", "users", column: "recorded_by_id", on_delete: :nullify
  add_foreign_key "giving_gifts", "users", on_delete: :nullify
  add_foreign_key "gratitude_entries", "posts", on_delete: :nullify
  add_foreign_key "gratitude_entries", "users", on_delete: :cascade
  add_foreign_key "invitations", "users", column: "invited_user_id"
  add_foreign_key "invitations", "users", column: "inviter_id"
  add_foreign_key "likes", "users"
  add_foreign_key "live_checkins", "live_events", on_delete: :cascade
  add_foreign_key "live_checkins", "users", on_delete: :cascade
  add_foreign_key "live_updates", "live_events", on_delete: :cascade
  add_foreign_key "live_updates", "users", on_delete: :cascade
  add_foreign_key "live_viewers", "live_events", on_delete: :cascade
  add_foreign_key "mentions", "users"
  add_foreign_key "message_blocks", "users", column: "blocked_id"
  add_foreign_key "message_blocks", "users", column: "blocker_id"
  add_foreign_key "messages", "conversations"
  add_foreign_key "messages", "messages", column: "reply_to_id", on_delete: :nullify
  add_foreign_key "messages", "reels", on_delete: :nullify
  add_foreign_key "messages", "statuses", on_delete: :nullify
  add_foreign_key "messages", "users", column: "sender_id"
  add_foreign_key "moderation_logs", "ai_moderation_reviews"
  add_foreign_key "moderation_logs", "users", column: "moderator_id"
  add_foreign_key "nearby_alerts", "users"
  add_foreign_key "nearby_alerts", "users", column: "subject_id", on_delete: :cascade
  add_foreign_key "notifications", "users"
  add_foreign_key "notifications", "users", column: "actor_id"
  add_foreign_key "office_briefings", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "office_conversations", "users"
  add_foreign_key "office_messages", "office_conversations"
  add_foreign_key "outreach_invites", "communities", on_delete: :nullify
  add_foreign_key "outreach_invites", "users", column: "sent_by_id", on_delete: :nullify
  add_foreign_key "outreach_opt_outs", "outreach_invites", on_delete: :nullify
  add_foreign_key "page_claims", "pages", on_delete: :cascade
  add_foreign_key "page_claims", "users", column: "claimed_by_id"
  add_foreign_key "page_claims", "users", column: "prepared_by_id"
  add_foreign_key "page_follows", "pages", on_delete: :cascade
  add_foreign_key "page_follows", "users", on_delete: :cascade
  add_foreign_key "page_memberships", "pages", on_delete: :cascade
  add_foreign_key "page_memberships", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "page_memberships", "users", on_delete: :cascade
  add_foreign_key "pages", "cities", on_delete: :nullify
  add_foreign_key "pages", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "pages", "users", column: "verified_by_id", on_delete: :nullify
  add_foreign_key "pathway_progresses", "users", on_delete: :cascade
  add_foreign_key "portfolio_items", "users"
  add_foreign_key "post_links", "posts", column: "source_post_id"
  add_foreign_key "post_links", "posts", column: "target_post_id"
  add_foreign_key "post_tags", "posts"
  add_foreign_key "post_tags", "tags"
  add_foreign_key "posts", "pages", on_delete: :nullify
  add_foreign_key "posts", "posts", column: "quoted_post_id", on_delete: :nullify
  add_foreign_key "posts", "rooms"
  add_foreign_key "posts", "series", on_delete: :nullify
  add_foreign_key "posts", "users"
  add_foreign_key "prayer_intercessions", "posts"
  add_foreign_key "prayer_intercessions", "users"
  add_foreign_key "profile_view_totals", "users", column: "viewed_id", on_delete: :cascade
  add_foreign_key "profile_view_weeks", "users", on_delete: :cascade
  add_foreign_key "profile_views", "users", column: "viewed_id", on_delete: :cascade
  add_foreign_key "profile_views", "users", column: "viewer_id", on_delete: :nullify
  add_foreign_key "profiles", "cities", on_delete: :nullify
  add_foreign_key "profiles", "users"
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "quiz_duels", "users", column: "guest_id", on_delete: :nullify
  add_foreign_key "quiz_duels", "users", column: "host_id", on_delete: :cascade
  add_foreign_key "quiz_duels", "users", column: "invitee_id", on_delete: :nullify
  add_foreign_key "quiz_duels", "users", column: "left_by_id", on_delete: :nullify
  add_foreign_key "quiz_duels", "users", column: "winner_id", on_delete: :nullify
  add_foreign_key "recent_searches", "users", on_delete: :cascade
  add_foreign_key "reel_comment_likes", "reel_comments", on_delete: :cascade
  add_foreign_key "reel_comment_likes", "users", on_delete: :cascade
  add_foreign_key "reel_comments", "reel_comments", column: "parent_id", on_delete: :cascade
  add_foreign_key "reel_comments", "reels", on_delete: :cascade
  add_foreign_key "reel_comments", "users", on_delete: :cascade
  add_foreign_key "reel_likes", "reels"
  add_foreign_key "reel_likes", "users"
  add_foreign_key "reel_saves", "reels", on_delete: :cascade
  add_foreign_key "reel_saves", "users", on_delete: :cascade
  add_foreign_key "reels", "users"
  add_foreign_key "reports", "users", column: "reporter_id"
  add_foreign_key "reports", "users", column: "reviewed_by_id"
  add_foreign_key "reshares", "posts"
  add_foreign_key "reshares", "users"
  add_foreign_key "resources", "resource_categories"
  add_foreign_key "resources", "users"
  add_foreign_key "resources", "users", column: "approved_by_id"
  add_foreign_key "room_champions", "rooms"
  add_foreign_key "room_champions", "users"
  add_foreign_key "room_champions", "users", column: "chosen_by_id", on_delete: :nullify
  add_foreign_key "room_idea_votes", "room_ideas"
  add_foreign_key "room_idea_votes", "users"
  add_foreign_key "room_ideas", "rooms", on_delete: :nullify
  add_foreign_key "room_ideas", "users"
  add_foreign_key "room_ideas", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "room_live_joins", "room_live_sessions"
  add_foreign_key "room_live_joins", "users"
  add_foreign_key "room_live_sessions", "rooms"
  add_foreign_key "room_live_sessions", "users", column: "started_by_id", on_delete: :nullify
  add_foreign_key "room_memberships", "rooms"
  add_foreign_key "room_memberships", "users"
  add_foreign_key "scheduled_messages", "conversations"
  add_foreign_key "scheduled_messages", "messages", on_delete: :nullify
  add_foreign_key "scheduled_messages", "users", column: "sender_id"
  add_foreign_key "scripture_citations", "posts", on_delete: :cascade
  add_foreign_key "security_codes", "users", on_delete: :cascade
  add_foreign_key "security_events", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "security_events", "users", on_delete: :cascade
  add_foreign_key "seed_events", "users", on_delete: :cascade
  add_foreign_key "seed_rank_ups", "users", on_delete: :cascade
  add_foreign_key "series", "users", on_delete: :cascade
  add_foreign_key "series_follows", "series", on_delete: :cascade
  add_foreign_key "series_follows", "users", on_delete: :cascade
  add_foreign_key "share_trailers", "posts"
  add_foreign_key "share_trailers", "users"
  add_foreign_key "skill_endorsements", "users"
  add_foreign_key "skill_endorsements", "users", column: "endorser_id"
  add_foreign_key "status_mutes", "users", column: "muted_id", on_delete: :cascade
  add_foreign_key "status_mutes", "users", on_delete: :cascade
  add_foreign_key "status_reactions", "statuses", on_delete: :cascade
  add_foreign_key "status_reactions", "users", on_delete: :cascade
  add_foreign_key "status_views", "statuses", on_delete: :cascade
  add_foreign_key "status_views", "users", column: "viewer_id", on_delete: :cascade
  add_foreign_key "statuses", "communities"
  add_foreign_key "statuses", "statuses", column: "reshare_of_id", on_delete: :nullify
  add_foreign_key "statuses", "users"
  add_foreign_key "statuses", "users", column: "reshared_from_id", on_delete: :nullify
  add_foreign_key "suggestion_dismissals", "users"
  add_foreign_key "suggestion_dismissals", "users", column: "dismissed_user_id"
  add_foreign_key "testimonials", "users"
  add_foreign_key "together_days", "users", on_delete: :cascade
  add_foreign_key "user_badges", "users"
  add_foreign_key "user_devices", "users", on_delete: :cascade
  add_foreign_key "user_languages", "users"
  add_foreign_key "user_reading_plans", "users"
  add_foreign_key "user_risk_profiles", "users"
  add_foreign_key "user_seen_quiz_questions", "bible_quiz_questions"
  add_foreign_key "user_seen_quiz_questions", "users"
  add_foreign_key "users", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "win_back_nudges", "users"
  add_foreign_key "word_hunt_finds", "users"
  add_foreign_key "word_hunt_finds", "word_hunts"
  add_foreign_key "word_hunts", "quiz_duels", on_delete: :cascade
end
