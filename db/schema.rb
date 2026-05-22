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

ActiveRecord::Schema[8.0].define(version: 2026_05_22_123000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "citext"
  enable_extension "pg_catalog.plpgsql"

  create_table "audit_logs", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "action", null: false
    t.string "auditable_type"
    t.bigint "auditable_id"
    t.inet "ip"
    t.string "user_agent"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["action"], name: "index_audit_logs_on_action"
    t.index ["actor_id"], name: "index_audit_logs_on_actor_id"
    t.index ["auditable_type", "auditable_id"], name: "index_audit_logs_on_auditable_type_and_auditable_id"
    t.index ["occurred_at"], name: "index_audit_logs_on_occurred_at"
  end

  create_table "auth_challenges", force: :cascade do |t|
    t.bigint "user_id"
    t.citext "email", null: false
    t.integer "login_method", null: false
    t.string "token_digest"
    t.string "code_digest"
    t.integer "uses_count", default: 0, null: false
    t.integer "max_uses", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.inet "requested_ip"
    t.string "requested_user_agent"
    t.inet "consumed_ip"
    t.string "consumed_user_agent"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code_digest"], name: "index_auth_challenges_on_code_digest", where: "(code_digest IS NOT NULL)"
    t.index ["email"], name: "index_auth_challenges_on_email"
    t.index ["expires_at"], name: "index_auth_challenges_on_expires_at"
    t.index ["token_digest"], name: "index_auth_challenges_on_token_digest", unique: true, where: "(token_digest IS NOT NULL)"
    t.index ["user_id"], name: "index_auth_challenges_on_user_id"
  end

  create_table "delivery_records", force: :cascade do |t|
    t.bigint "email_message_id", null: false
    t.bigint "discussion_group_id", null: false
    t.bigint "membership_id", null: false
    t.bigint "user_id", null: false
    t.citext "recipient_email", null: false
    t.string "postmark_message_id"
    t.string "idempotency_key", null: false
    t.integer "status", default: 0, null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "submitted_at"
    t.datetime "delivered_at"
    t.datetime "failed_at"
    t.datetime "next_attempt_at"
    t.text "last_error"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["discussion_group_id"], name: "index_delivery_records_on_discussion_group_id"
    t.index ["email_message_id", "membership_id"], name: "index_delivery_records_on_email_message_id_and_membership_id", unique: true
    t.index ["email_message_id"], name: "index_delivery_records_on_email_message_id"
    t.index ["idempotency_key"], name: "index_delivery_records_on_idempotency_key", unique: true
    t.index ["membership_id"], name: "index_delivery_records_on_membership_id"
    t.index ["postmark_message_id"], name: "index_delivery_records_on_postmark_message_id", unique: true, where: "(postmark_message_id IS NOT NULL)"
    t.index ["recipient_email"], name: "index_delivery_records_on_recipient_email"
    t.index ["status"], name: "index_delivery_records_on_status"
    t.index ["user_id"], name: "index_delivery_records_on_user_id"
  end

  create_table "discussion_groups", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.citext "posting_address", null: false
    t.text "description"
    t.integer "status", default: 0, null: false
    t.integer "visibility", default: 0, null: false
    t.integer "posting_policy", default: 0, null: false
    t.integer "moderation_policy", default: 0, null: false
    t.integer "archive_visibility", default: 0, null: false
    t.string "subject_prefix"
    t.boolean "subject_prefix_enabled", default: true, null: false
    t.string "list_id", null: false
    t.integer "max_attachment_bytes", default: 10485760, null: false
    t.text "allowed_attachment_types", default: [], null: false, array: true
    t.bigint "created_by_id"
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_discussion_groups_on_created_by_id"
    t.index ["list_id"], name: "index_discussion_groups_on_list_id", unique: true
    t.index ["posting_address"], name: "index_discussion_groups_on_posting_address", unique: true
    t.index ["slug"], name: "index_discussion_groups_on_slug", unique: true
    t.index ["status"], name: "index_discussion_groups_on_status"
    t.index ["visibility"], name: "index_discussion_groups_on_visibility"
  end

  create_table "email_attachments", force: :cascade do |t|
    t.bigint "email_message_id", null: false
    t.string "filename", null: false
    t.string "content_type", null: false
    t.bigint "byte_size", null: false
    t.string "checksum", null: false
    t.string "storage_key", null: false
    t.integer "status", default: 0, null: false
    t.string "rejection_reason"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_message_id"], name: "index_email_attachments_on_email_message_id"
    t.index ["status"], name: "index_email_attachments_on_status"
    t.index ["storage_key"], name: "index_email_attachments_on_storage_key", unique: true
  end

  create_table "email_messages", force: :cascade do |t|
    t.bigint "discussion_group_id", null: false
    t.bigint "message_thread_id"
    t.bigint "author_id"
    t.bigint "membership_id"
    t.string "postmark_inbound_id"
    t.string "message_id"
    t.string "subject", null: false
    t.citext "from_email", null: false
    t.string "from_name"
    t.citext "reply_to_email"
    t.text "to_addresses", default: [], null: false, array: true
    t.text "cc_addresses", default: [], null: false, array: true
    t.text "references_header", default: [], null: false, array: true
    t.string "in_reply_to"
    t.text "body_text", null: false
    t.string "body_digest", null: false
    t.integer "status", default: 0, null: false
    t.integer "moderation_status", default: 0, null: false
    t.boolean "loop_detected", default: false, null: false
    t.boolean "auto_submitted", default: false, null: false
    t.integer "attachments_count", default: 0, null: false
    t.datetime "received_at", null: false
    t.datetime "archived_at"
    t.jsonb "raw_headers", default: {}, null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "to_tsvector('simple'::regconfig, (((((((COALESCE(subject, ''::character varying))::text || ' '::text) || (COALESCE(from_name, ''::character varying))::text) || ' '::text) || COALESCE((from_email)::text, ''::text)) || ' '::text) || COALESCE(body_text, ''::text)))", name: "index_email_messages_on_archive_search", where: "(status = ANY (ARRAY[0, 4]))", using: :gin
    t.index ["author_id"], name: "index_email_messages_on_author_id"
    t.index ["body_digest"], name: "index_email_messages_on_body_digest"
    t.index ["discussion_group_id", "received_at"], name: "index_email_messages_on_discussion_group_id_and_received_at"
    t.index ["discussion_group_id"], name: "index_email_messages_on_discussion_group_id"
    t.index ["membership_id"], name: "index_email_messages_on_membership_id"
    t.index ["message_id"], name: "index_email_messages_on_message_id", unique: true, where: "(message_id IS NOT NULL)"
    t.index ["message_thread_id"], name: "index_email_messages_on_message_thread_id"
    t.index ["moderation_status"], name: "index_email_messages_on_moderation_status"
    t.index ["postmark_inbound_id"], name: "index_email_messages_on_postmark_inbound_id", unique: true, where: "(postmark_inbound_id IS NOT NULL)"
    t.index ["status"], name: "index_email_messages_on_status"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "discussion_group_id", null: false
    t.bigint "user_id", null: false
    t.integer "role", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.boolean "delivery_enabled", default: true, null: false
    t.boolean "moderation_required", default: false, null: false
    t.datetime "invited_at"
    t.datetime "joined_at"
    t.datetime "left_at"
    t.datetime "suspended_at"
    t.datetime "removed_at"
    t.integer "bounce_count", default: 0, null: false
    t.integer "complaint_count", default: 0, null: false
    t.string "last_delivery_status"
    t.datetime "last_delivery_event_at"
    t.bigint "invited_by_id"
    t.bigint "changed_by_id"
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["changed_by_id"], name: "index_memberships_on_changed_by_id"
    t.index ["discussion_group_id", "user_id"], name: "index_memberships_on_discussion_group_id_and_user_id", unique: true
    t.index ["discussion_group_id"], name: "index_memberships_on_discussion_group_id"
    t.index ["invited_by_id"], name: "index_memberships_on_invited_by_id"
    t.index ["role"], name: "index_memberships_on_role"
    t.index ["status"], name: "index_memberships_on_status"
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "message_threads", force: :cascade do |t|
    t.bigint "discussion_group_id", null: false
    t.string "subject", null: false
    t.string "normalized_subject", null: false
    t.string "root_message_id"
    t.datetime "last_message_at"
    t.integer "messages_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["discussion_group_id", "normalized_subject"], name: "idx_on_discussion_group_id_normalized_subject_4d3c3f608c"
    t.index ["discussion_group_id", "root_message_id"], name: "idx_on_discussion_group_id_root_message_id_247a07c3e0", unique: true, where: "(root_message_id IS NOT NULL)"
    t.index ["discussion_group_id"], name: "index_message_threads_on_discussion_group_id"
    t.index ["last_message_at"], name: "index_message_threads_on_last_message_at"
  end

  create_table "moderation_records", force: :cascade do |t|
    t.bigint "discussion_group_id", null: false
    t.bigint "email_message_id", null: false
    t.bigint "membership_id"
    t.bigint "moderator_id"
    t.integer "status", default: 0, null: false
    t.string "reason"
    t.datetime "decided_at"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["discussion_group_id", "status"], name: "index_moderation_records_on_discussion_group_id_and_status"
    t.index ["discussion_group_id"], name: "index_moderation_records_on_discussion_group_id"
    t.index ["email_message_id"], name: "index_moderation_records_on_email_message_id"
    t.index ["membership_id"], name: "index_moderation_records_on_membership_id"
    t.index ["moderator_id"], name: "index_moderation_records_on_moderator_id"
    t.index ["status"], name: "index_moderation_records_on_status"
  end

  create_table "operation_logs", force: :cascade do |t|
    t.integer "severity", default: 0, null: false
    t.string "component", null: false
    t.string "message", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["component"], name: "index_operation_logs_on_component"
    t.index ["occurred_at"], name: "index_operation_logs_on_occurred_at"
    t.index ["severity"], name: "index_operation_logs_on_severity"
  end

  create_table "suppressions", force: :cascade do |t|
    t.citext "email", null: false
    t.integer "reason", null: false
    t.integer "status", default: 0, null: false
    t.string "source"
    t.string "postmark_record_id"
    t.datetime "occurred_at", null: false
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email", "status"], name: "index_suppressions_on_email_and_status"
    t.index ["reason"], name: "index_suppressions_on_reason"
  end

  create_table "unsubscribe_tokens", force: :cascade do |t|
    t.bigint "membership_id", null: false
    t.bigint "delivery_record_id"
    t.string "token_digest", null: false
    t.integer "purpose", default: 0, null: false
    t.datetime "expires_at"
    t.datetime "used_at"
    t.inet "used_ip"
    t.string "used_user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["delivery_record_id"], name: "index_unsubscribe_tokens_on_delivery_record_id"
    t.index ["expires_at"], name: "index_unsubscribe_tokens_on_expires_at"
    t.index ["membership_id"], name: "index_unsubscribe_tokens_on_membership_id"
    t.index ["token_digest"], name: "index_unsubscribe_tokens_on_token_digest", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.citext "email", null: false
    t.string "display_name"
    t.integer "role", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.datetime "last_login_at"
    t.inet "last_login_ip"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["role"], name: "index_users_on_role"
    t.index ["status"], name: "index_users_on_status"
  end

  create_table "webhook_events", force: :cascade do |t|
    t.string "provider", null: false
    t.string "event_type", null: false
    t.string "event_key", null: false
    t.string "payload_digest", null: false
    t.integer "status", default: 0, null: false
    t.datetime "received_at", null: false
    t.datetime "processed_at"
    t.text "last_error"
    t.jsonb "payload", default: {}, null: false
    t.jsonb "headers", default: {}, null: false
    t.text "raw_payload"
    t.integer "processing_attempts", default: 0, null: false
    t.jsonb "metadata", default: {}, null: false
    t.jsonb "related_records", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_type"], name: "index_webhook_events_on_event_type"
    t.index ["provider", "event_type", "event_key"], name: "index_webhook_events_on_provider_and_event_type_and_event_key", unique: true
    t.index ["received_at"], name: "index_webhook_events_on_received_at"
    t.index ["status"], name: "index_webhook_events_on_status"
  end

  add_foreign_key "audit_logs", "users", column: "actor_id"
  add_foreign_key "auth_challenges", "users"
  add_foreign_key "delivery_records", "discussion_groups"
  add_foreign_key "delivery_records", "email_messages"
  add_foreign_key "delivery_records", "memberships"
  add_foreign_key "delivery_records", "users"
  add_foreign_key "discussion_groups", "users", column: "created_by_id"
  add_foreign_key "email_attachments", "email_messages"
  add_foreign_key "email_messages", "discussion_groups"
  add_foreign_key "email_messages", "memberships"
  add_foreign_key "email_messages", "message_threads"
  add_foreign_key "email_messages", "users", column: "author_id"
  add_foreign_key "memberships", "discussion_groups"
  add_foreign_key "memberships", "users"
  add_foreign_key "memberships", "users", column: "changed_by_id"
  add_foreign_key "memberships", "users", column: "invited_by_id"
  add_foreign_key "message_threads", "discussion_groups"
  add_foreign_key "moderation_records", "discussion_groups"
  add_foreign_key "moderation_records", "email_messages"
  add_foreign_key "moderation_records", "memberships"
  add_foreign_key "moderation_records", "users", column: "moderator_id"
  add_foreign_key "unsubscribe_tokens", "delivery_records"
  add_foreign_key "unsubscribe_tokens", "memberships"
end
