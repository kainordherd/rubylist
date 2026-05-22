require "test_helper"

class Email::ProcessPostmarkWebhookJobTest < ActiveSupport::TestCase
  test "routes unknown Postmark events to unknown handler" do
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "unknown",
      event_key: SecureRandom.uuid,
      payload_digest: SecureRandom.hex(16),
      received_at: Time.current,
      payload: { "RecordType" => "FutureEvent" }
    )

    Email::ProcessPostmarkWebhookJob.new.perform(event.id)

    assert_predicate event.reload, :processed?
    assert_equal "unknown_event_type", event.metadata["business_status"]
  end

  test "processing a webhook job twice is idempotent" do
    delivery = create_delivery_record
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "bounce",
      event_key: SecureRandom.uuid,
      payload_digest: SecureRandom.hex(16),
      received_at: Time.current,
      payload: {
        "ID" => "bounce-once",
        "Email" => delivery.recipient_email,
        "MessageID" => "postmark-idempotent",
        "Description" => "hard bounce",
        "Type" => "HardBounce",
        "Metadata" => { "delivery-record-id" => delivery.id.to_s }
      }
    )

    2.times { Email::ProcessPostmarkWebhookJob.new.perform(event.id) }

    assert_predicate event.reload, :processed?
    assert_equal 1, event.processing_attempts
    assert_equal 1, delivery.membership.reload.bounce_count
    assert_predicate delivery.reload, :bounced?
  end

  private

  def create_delivery_record
    group = create_group(name: "Webhook Job")
    user = create_user(email: "webhook-job-recipient@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: user,
      subject: "Topic",
      from_email: user.email,
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      received_at: Time.current,
      archived_at: Time.current
    )
    message.delivery_records.create!(
      discussion_group: group,
      membership:,
      user:,
      recipient_email: user.email,
      idempotency_key: SecureRandom.hex(16),
      status: :queued
    )
  end
end
