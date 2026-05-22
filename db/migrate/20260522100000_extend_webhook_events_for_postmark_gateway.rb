class ExtendWebhookEventsForPostmarkGateway < ActiveRecord::Migration[8.0]
  def change
    add_column :webhook_events, :raw_payload, :text
    add_column :webhook_events, :processing_attempts, :integer, null: false, default: 0
    add_column :webhook_events, :metadata, :jsonb, null: false, default: {}
    add_column :webhook_events, :related_records, :jsonb, null: false, default: {}
  end
end
