require "test_helper"

class Email::InboundProcessorTest < ActiveSupport::TestCase
  test "archives member message and enqueues fanout" do
    group = create_group
    user = create_user(email: "sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-1",
      payload_digest: "abc",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: group.posting_address)
    )

    Email::InboundProcessor.new(event).call

    message = group.email_messages.sole
    assert_equal "Hello list", message.subject
    assert_equal user, message.author
    assert message.archived?
    assert event.reload.processed?
    assert_equal 1, Email::DistributeMessageJob.jobs.size
  end

  test "non-member messages can be queued for moderation by policy" do
    group = create_group
    group.update!(posting_policy: :moderated_non_members)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-2",
      payload_digest: "def",
      received_at: Time.current,
      payload: inbound_payload(from: "outsider@example.com", to: group.posting_address)
    )

    Email::InboundProcessor.new(event).call

    message = group.email_messages.sole
    assert message.pending_moderation?
    assert message.moderation_pending?
    assert_equal 1, group.moderation_records.pending.count
    assert_empty Email::DistributeMessageJob.jobs
  end

  test "unknown recipient list is logged and does not retry forever" do
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unknown",
      payload_digest: "ghi",
      received_at: Time.current,
      payload: inbound_payload(from: "sender@example.com", to: "missing@example.com")
    )

    Email::InboundProcessor.new(event).call

    assert event.reload.processed?
    assert_equal 0, EmailMessage.count
    log = OperationLog.where(component: "inbound_email").sole
    assert_equal "no active discussion group for inbound recipients", log.message
  end

  test "missing message id gets persisted fallback for future threading" do
    group = create_group
    user = create_user(email: "sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    payload = inbound_payload(from: user.email, to: group.posting_address)
    payload.delete("MessageID")
    payload["Headers"] = []
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-no-message-id",
      payload_digest: "jkl",
      received_at: Time.current,
      payload:
    )

    Email::InboundProcessor.new(event).call

    message = group.email_messages.sole
    assert_match(/\A<rubylist-[^@]+@localhost>\z/, message.message_id)
  end

  test "duplicate message id rejection uses a synthetic archive id" do
    group = create_group
    user = create_user(email: "sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    original_payload = inbound_payload(from: user.email, to: group.posting_address)
    duplicate_payload = inbound_payload(from: user.email, to: group.posting_address)
    duplicate_payload["MessageID"] = original_payload["MessageID"]
    duplicate_payload["Headers"] = original_payload["Headers"]

    original_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-original",
      payload_digest: "original",
      received_at: Time.current,
      payload: original_payload
    )
    duplicate_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-duplicate",
      payload_digest: "duplicate",
      received_at: Time.current,
      payload: duplicate_payload
    )

    Email::InboundProcessor.new(original_event).call
    Email::InboundProcessor.new(duplicate_event).call

    rejected = group.email_messages.rejected.sole
    assert duplicate_event.reload.processed?
    assert_match(/\A<rubylist-rejected-[^@]+@localhost>\z/, rejected.message_id)
    assert_equal original_payload["MessageID"], rejected.metadata["original_message_id"]
    assert_equal "message id already archived", rejected.metadata["rejection_reason"]
  end

  test "duplicate recent content without message id is rejected" do
    group = create_group
    user = create_user(email: "no-id-sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    first_payload = inbound_payload(from: user.email, to: group.posting_address)
    second_payload = first_payload.deep_dup
    first_payload.delete("MessageID")
    first_payload["Headers"] = []
    second_payload.delete("MessageID")
    second_payload["Headers"] = []
    second_payload["ID"] = SecureRandom.uuid

    first_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "content-original",
      payload_digest: "content-original",
      received_at: Time.current,
      payload: first_payload
    )
    second_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "content-duplicate",
      payload_digest: "content-duplicate",
      received_at: Time.current,
      payload: second_payload
    )

    Email::InboundProcessor.new(first_event).call
    Email::InboundProcessor.new(second_event).call

    assert_equal 1, group.email_messages.archived.count
    rejected = group.email_messages.rejected.sole
    assert second_event.reload.processed?
    assert_equal "duplicate recent message content", rejected.metadata["rejection_reason"]
  end

  private

  def inbound_payload(from:, to:)
    message_id = "<#{SecureRandom.uuid}@example.com>"
    {
      "ID" => SecureRandom.uuid,
      "MessageID" => message_id,
      "Subject" => "Hello list",
      "From" => from,
      "FromFull" => { "Email" => from, "Name" => "Sender" },
      "To" => to,
      "ToFull" => [ { "Email" => to, "Name" => "List" } ],
      "TextBody" => "first line\nsecond line",
      "Date" => Time.current.rfc2822,
      "Headers" => [
        { "Name" => "Message-ID", "Value" => message_id }
      ],
      "Attachments" => []
    }
  end
end
