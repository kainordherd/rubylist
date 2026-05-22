require "test_helper"

class Email::BounceHandlerTest < ActiveSupport::TestCase
  test "bounce without delivery correlation logs and leaves records unchanged" do
    delivery = create_delivery_record
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "bounce",
      event_key: "uncorrelated-bounce",
      payload_digest: "bounce-1",
      received_at: Time.current,
      payload: {
        "Email" => delivery.recipient_email,
        "Description" => "hard bounce",
        "Type" => "HardBounce"
      }
    )

    Email::BounceHandler.new(event, kind: "bounce").call

    assert event.reload.processed?
    assert delivery.reload.queued?
    log = OperationLog.where(component: "postmark_webhook").sole
    assert_equal "delivery record not found for Postmark event", log.message
  end

  test "hard bounce with metadata marks delivery and membership undeliverable" do
    delivery = create_delivery_record
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "bounce",
      event_key: "correlated-bounce",
      payload_digest: "bounce-2",
      received_at: Time.current,
      payload: {
        "Email" => delivery.recipient_email,
        "MessageID" => "postmark-id",
        "Description" => "hard bounce",
        "Type" => "HardBounce",
        "Metadata" => { "delivery-record-id" => delivery.id.to_s }
      }
    )

    Email::BounceHandler.new(event, kind: "bounce").call

    assert delivery.reload.bounced?
    assert_equal "postmark-id", delivery.postmark_message_id
    assert delivery.membership.reload.undeliverable?
    assert Suppression.active.exists?(email: delivery.recipient_email)
  end

  private

  def create_delivery_record
    group = create_group
    user = create_user(email: "recipient@example.com")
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
