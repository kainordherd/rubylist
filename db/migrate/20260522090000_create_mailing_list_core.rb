class CreateMailingListCore < ActiveRecord::Migration[8.0]
  def change
    enable_extension "citext" unless extension_enabled?("citext")

    create_table :users do |t|
      t.citext :email, null: false
      t.string :display_name
      t.integer :role, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.datetime :last_login_at
      t.inet :last_login_ip
      t.timestamps
    end
    add_index :users, :email, unique: true
    add_index :users, :role
    add_index :users, :status

    create_table :auth_challenges do |t|
      t.references :user, foreign_key: true
      t.citext :email, null: false
      t.integer :login_method, null: false
      t.string :token_digest
      t.string :code_digest
      t.integer :uses_count, null: false, default: 0
      t.integer :max_uses, null: false, default: 1
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.inet :requested_ip
      t.string :requested_user_agent
      t.inet :consumed_ip
      t.string :consumed_user_agent
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :auth_challenges, :email
    add_index :auth_challenges, :expires_at
    add_index :auth_challenges, :token_digest, unique: true, where: "token_digest IS NOT NULL"
    add_index :auth_challenges, :code_digest, where: "code_digest IS NOT NULL"

    create_table :discussion_groups do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.citext :posting_address, null: false
      t.text :description
      t.integer :status, null: false, default: 0
      t.integer :visibility, null: false, default: 0
      t.integer :posting_policy, null: false, default: 0
      t.integer :moderation_policy, null: false, default: 0
      t.integer :archive_visibility, null: false, default: 0
      t.string :subject_prefix
      t.boolean :subject_prefix_enabled, null: false, default: true
      t.string :list_id, null: false
      t.integer :max_attachment_bytes, null: false, default: 10.megabytes
      t.text :allowed_attachment_types, array: true, null: false, default: []
      t.references :created_by, foreign_key: { to_table: :users }
      t.jsonb :settings, null: false, default: {}
      t.timestamps
    end
    add_index :discussion_groups, :slug, unique: true
    add_index :discussion_groups, :posting_address, unique: true
    add_index :discussion_groups, :list_id, unique: true
    add_index :discussion_groups, :status
    add_index :discussion_groups, :visibility

    create_table :memberships do |t|
      t.references :discussion_group, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :role, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.boolean :delivery_enabled, null: false, default: true
      t.boolean :moderation_required, null: false, default: false
      t.datetime :invited_at
      t.datetime :joined_at
      t.datetime :left_at
      t.datetime :suspended_at
      t.datetime :removed_at
      t.integer :bounce_count, null: false, default: 0
      t.integer :complaint_count, null: false, default: 0
      t.string :last_delivery_status
      t.datetime :last_delivery_event_at
      t.references :invited_by, foreign_key: { to_table: :users }
      t.references :changed_by, foreign_key: { to_table: :users }
      t.jsonb :settings, null: false, default: {}
      t.timestamps
    end
    add_index :memberships, [ :discussion_group_id, :user_id ], unique: true
    add_index :memberships, :status
    add_index :memberships, :role

    create_table :message_threads do |t|
      t.references :discussion_group, null: false, foreign_key: true
      t.string :subject, null: false
      t.string :normalized_subject, null: false
      t.string :root_message_id
      t.datetime :last_message_at
      t.integer :messages_count, null: false, default: 0
      t.timestamps
    end
    add_index :message_threads, [ :discussion_group_id, :root_message_id ], unique: true, where: "root_message_id IS NOT NULL"
    add_index :message_threads, [ :discussion_group_id, :normalized_subject ]
    add_index :message_threads, :last_message_at

    create_table :email_messages do |t|
      t.references :discussion_group, null: false, foreign_key: true
      t.references :message_thread, foreign_key: true
      t.references :author, foreign_key: { to_table: :users }
      t.references :membership, foreign_key: true
      t.string :postmark_inbound_id
      t.string :message_id
      t.string :subject, null: false
      t.citext :from_email, null: false
      t.string :from_name
      t.citext :reply_to_email
      t.text :to_addresses, array: true, null: false, default: []
      t.text :cc_addresses, array: true, null: false, default: []
      t.text :references_header, array: true, null: false, default: []
      t.string :in_reply_to
      t.text :body_text, null: false
      t.string :body_digest, null: false
      t.integer :status, null: false, default: 0
      t.integer :moderation_status, null: false, default: 0
      t.boolean :loop_detected, null: false, default: false
      t.boolean :auto_submitted, null: false, default: false
      t.integer :attachments_count, null: false, default: 0
      t.datetime :received_at, null: false
      t.datetime :archived_at
      t.jsonb :raw_headers, null: false, default: {}
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :email_messages, :postmark_inbound_id, unique: true, where: "postmark_inbound_id IS NOT NULL"
    add_index :email_messages, :message_id, unique: true, where: "message_id IS NOT NULL"
    add_index :email_messages, [ :discussion_group_id, :received_at ]
    add_index :email_messages, :status
    add_index :email_messages, :moderation_status
    add_index :email_messages, :body_digest

    create_table :email_attachments do |t|
      t.references :email_message, null: false, foreign_key: true
      t.string :filename, null: false
      t.string :content_type, null: false
      t.bigint :byte_size, null: false
      t.string :checksum, null: false
      t.string :storage_key, null: false
      t.integer :status, null: false, default: 0
      t.string :rejection_reason
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :email_attachments, :storage_key, unique: true
    add_index :email_attachments, :status

    create_table :moderation_records do |t|
      t.references :discussion_group, null: false, foreign_key: true
      t.references :email_message, null: false, foreign_key: true
      t.references :membership, foreign_key: true
      t.references :moderator, foreign_key: { to_table: :users }
      t.integer :status, null: false, default: 0
      t.string :reason
      t.datetime :decided_at
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :moderation_records, :status
    add_index :moderation_records, [ :discussion_group_id, :status ]

    create_table :delivery_records do |t|
      t.references :email_message, null: false, foreign_key: true
      t.references :discussion_group, null: false, foreign_key: true
      t.references :membership, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.citext :recipient_email, null: false
      t.string :postmark_message_id
      t.string :idempotency_key, null: false
      t.integer :status, null: false, default: 0
      t.integer :attempts, null: false, default: 0
      t.datetime :submitted_at
      t.datetime :delivered_at
      t.datetime :failed_at
      t.datetime :next_attempt_at
      t.text :last_error
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
    add_index :delivery_records, :idempotency_key, unique: true
    add_index :delivery_records, :postmark_message_id, unique: true, where: "postmark_message_id IS NOT NULL"
    add_index :delivery_records, [ :email_message_id, :membership_id ], unique: true
    add_index :delivery_records, :status
    add_index :delivery_records, :recipient_email

    create_table :webhook_events do |t|
      t.string :provider, null: false
      t.string :event_type, null: false
      t.string :event_key, null: false
      t.string :payload_digest, null: false
      t.integer :status, null: false, default: 0
      t.datetime :received_at, null: false
      t.datetime :processed_at
      t.text :last_error
      t.jsonb :payload, null: false, default: {}
      t.jsonb :headers, null: false, default: {}
      t.timestamps
    end
    add_index :webhook_events, [ :provider, :event_type, :event_key ], unique: true
    add_index :webhook_events, :event_type
    add_index :webhook_events, :status
    add_index :webhook_events, :received_at

    create_table :suppressions do |t|
      t.citext :email, null: false
      t.integer :reason, null: false
      t.integer :status, null: false, default: 0
      t.string :source
      t.string :postmark_record_id
      t.datetime :occurred_at, null: false
      t.jsonb :details, null: false, default: {}
      t.timestamps
    end
    add_index :suppressions, [ :email, :status ]
    add_index :suppressions, :reason

    create_table :unsubscribe_tokens do |t|
      t.references :membership, null: false, foreign_key: true
      t.references :delivery_record, foreign_key: true
      t.string :token_digest, null: false
      t.integer :purpose, null: false, default: 0
      t.datetime :expires_at
      t.datetime :used_at
      t.inet :used_ip
      t.string :used_user_agent
      t.timestamps
    end
    add_index :unsubscribe_tokens, :token_digest, unique: true
    add_index :unsubscribe_tokens, :expires_at

    create_table :audit_logs do |t|
      t.references :actor, foreign_key: { to_table: :users }
      t.string :action, null: false
      t.string :auditable_type
      t.bigint :auditable_id
      t.inet :ip
      t.string :user_agent
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :audit_logs, [ :auditable_type, :auditable_id ]
    add_index :audit_logs, :action
    add_index :audit_logs, :occurred_at

    create_table :operation_logs do |t|
      t.integer :severity, null: false, default: 0
      t.string :component, null: false
      t.string :message, null: false
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :operation_logs, :severity
    add_index :operation_logs, :component
    add_index :operation_logs, :occurred_at
  end
end
