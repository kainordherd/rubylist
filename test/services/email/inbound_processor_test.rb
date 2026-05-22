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
    assert_equal "accepted", event.metadata["business_status"]
    assert_equal 1, event.processing_attempts
    assert_equal 1, Email::DistributeMessageJob.jobs.size
  end

  test "routes arbitrary group slug address under inbound domain" do
    group = create_group(name: "Product")
    user = create_user(email: "product-sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-product-slug",
      payload_digest: "product-slug",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: "product@#{Rails.application.config.x.inbound_mail_domain}")
    )

    Email::InboundProcessor.new(event).call

    assert_equal group, EmailMessage.sole.discussion_group
    assert_equal [ "product@#{Rails.application.config.x.inbound_mail_domain}" ], event.reload.metadata.dig("inbound_route", "matched_addresses")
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
    assert_equal "held_for_moderation", event.reload.metadata["business_status"]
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
    assert_equal "rejected", event.metadata["business_status"]
    assert_equal "no active discussion group for inbound recipients", event.metadata["business_reason"]
    assert_equal 0, EmailMessage.count
    log = OperationLog.where(component: "inbound_email").sole
    assert_equal "inbound recipient route rejected", log.message
  end

  test "unauthorized sender is archived as a rejected message" do
    group = create_group
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unauthorized",
      payload_digest: "unauthorized",
      received_at: Time.current,
      payload: inbound_payload(from: "outsider@example.com", to: group.posting_address)
    )

    Email::InboundProcessor.new(event).call

    message = group.email_messages.sole
    assert_predicate message, :rejected?
    assert_equal "sender is not an active member", message.metadata["rejection_reason"]
    assert_equal "rejected", event.reload.metadata["business_status"]
    assert_empty Email::DistributeMessageJob.jobs
  end

  test "does not broadcast to multiple addressed discussion groups" do
    engineering = create_group(name: "Engineering")
    product = create_group(name: "Product")
    sender = create_user(email: "multi-list-sender@example.com")
    engineering.memberships.create!(user: sender, status: :active, joined_at: Time.current)
    product.memberships.create!(user: sender, status: :active, joined_at: Time.current)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-multiple-groups",
      payload_digest: "multiple-groups",
      received_at: Time.current,
      payload: inbound_payload(from: sender.email, to: engineering.posting_address, cc: product.posting_address)
    )

    Email::InboundProcessor.new(event).call

    rejected = EmailMessage.rejected.sole
    assert_equal engineering, rejected.discussion_group
    assert_equal "message addressed to multiple discussion groups", rejected.metadata["rejection_reason"]
    assert_equal [ engineering.id, product.id ], event.reload.metadata.dig("inbound_route", "group_ids")
    assert_empty Email::DistributeMessageJob.jobs
  end

  test "unsubscribe plus address updates active membership without creating a post" do
    group = create_group
    user = create_user(email: "unsubscribe-sender@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    _token_record, raw_token = Email::UnsubscribeTokenIssuer.new(membership:).call
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unsubscribe",
      payload_digest: "unsubscribe",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: group.command_address("unsubscribe", raw_token))
    )

    Email::InboundProcessor.new(event).call

    assert_predicate membership.reload, :left?
    assert_not membership.delivery_enabled?
    assert membership.unsubscribe_tokens.sole.used_at?
    assert_equal 0, EmailMessage.count
    assert_equal "unsubscribe_processed", event.reload.metadata["business_status"]
  end

  test "unsubscribe plus address rejects bad token" do
    group = create_group
    user = create_user(email: "unsubscribe-bad-token@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unsubscribe-bad-token",
      payload_digest: "unsubscribe-bad-token",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: group.command_address("unsubscribe", "badtoken"))
    )

    Email::InboundProcessor.new(event).call

    assert_predicate membership.reload, :active?
    assert membership.delivery_enabled?
    assert_equal 0, EmailMessage.count
    assert_equal "rejected", event.reload.metadata["business_status"]
    assert_equal "unsubscribe token is invalid", event.metadata["business_reason"]
  end

  test "bare unsubscribe plus address is rejected" do
    group = create_group
    user = create_user(email: "unsubscribe-no-token@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unsubscribe-no-token",
      payload_digest: "unsubscribe-no-token",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: group.command_address("unsubscribe"))
    )

    Email::InboundProcessor.new(event).call

    assert_predicate membership.reload, :active?
    assert membership.delivery_enabled?
    assert_equal "rejected", event.reload.metadata["business_status"]
    assert_equal "unsubscribe token is invalid", event.metadata["business_reason"]
  end

  test "unsubscribe plus address rejects token for another member" do
    group = create_group
    owner = create_user(email: "token-owner@example.com")
    sender = create_user(email: "token-replay@example.com")
    owner_membership = group.memberships.create!(user: owner, status: :active, joined_at: Time.current)
    sender_membership = group.memberships.create!(user: sender, status: :active, joined_at: Time.current)
    _token_record, raw_token = Email::UnsubscribeTokenIssuer.new(membership: owner_membership).call
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-unsubscribe-wrong-sender",
      payload_digest: "unsubscribe-wrong-sender",
      received_at: Time.current,
      payload: inbound_payload(from: sender.email, to: group.command_address("unsubscribe", raw_token))
    )

    Email::InboundProcessor.new(event).call

    assert_predicate owner_membership.reload, :active?
    assert_predicate sender_membership.reload, :active?
    assert_equal "rejected", event.reload.metadata["business_status"]
  end

  test "moderation plus address is classified as a moderation command" do
    group = create_group
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "inbound-moderation-command",
      payload_digest: "moderation-command",
      received_at: Time.current,
      payload: inbound_payload(from: "moderator@example.com", to: group.command_address("moderate", "abc123"))
    )

    Email::InboundProcessor.new(event).call

    assert_equal "unsupported", event.reload.metadata["business_status"]
    assert_equal "email moderation commands are not supported", event.metadata["business_reason"]
    assert_equal "moderation", event.metadata.dig("inbound_route", "command")
    assert_equal 0, EmailMessage.count
  end

  test "reply threading uses in-reply-to before tokenized recipient fallback" do
    group = create_group
    user = create_user(email: "thread-sender@example.com")
    group.memberships.create!(user:, status: :active, joined_at: Time.current)
    root_id = "<root-thread@example.com>"
    first_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "thread-root",
      payload_digest: "thread-root",
      received_at: Time.current,
      payload: inbound_payload(from: user.email, to: group.posting_address, message_id: root_id, subject: "Thread topic")
    )
    Email::InboundProcessor.new(first_event).call
    root_thread = group.email_messages.sole.message_thread

    reply_id = "<reply-thread@example.com>"
    reply_event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: "thread-reply",
      payload_digest: "thread-reply",
      received_at: Time.current,
      payload: inbound_payload(
        from: user.email,
        to: group.command_address("thread", "visible-token"),
        message_id: reply_id,
        subject: "Re: Changed subject",
        headers: [
          { "Name" => "Message-ID", "Value" => reply_id },
          { "Name" => "In-Reply-To", "Value" => root_id },
          { "Name" => "References", "Value" => "#{root_id} <older@example.com>" }
        ]
      )
    )

    Email::InboundProcessor.new(reply_event).call

    assert_equal 2, group.email_messages.count
    assert_equal root_thread, group.email_messages.find_by!(message_id: reply_id).message_thread
    assert_equal "post", reply_event.reload.metadata.dig("inbound_route", "command")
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
    assert_match(/\A<rubylist-[^@]+@#{Regexp.escape(Rails.application.config.x.mail_domain)}>\z/, message.message_id)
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
    assert_match(/\A<rubylist-rejected-[^@]+@#{Regexp.escape(Rails.application.config.x.mail_domain)}>\z/, rejected.message_id)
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

  def inbound_payload(from:, to:, cc: nil, message_id: "<#{SecureRandom.uuid}@example.com>", subject: "Hello list", headers: nil)
    headers ||= [
      { "Name" => "Message-ID", "Value" => message_id }
    ]
    {
      "ID" => SecureRandom.uuid,
      "MessageID" => message_id,
      "Subject" => subject,
      "From" => from,
      "FromFull" => { "Email" => from, "Name" => "Sender" },
      "To" => to,
      "ToFull" => [ { "Email" => to, "Name" => "List" } ],
      "Cc" => cc,
      "CcFull" => cc.present? ? [ { "Email" => cc, "Name" => "Copied List" } ] : [],
      "TextBody" => "first line\nsecond line",
      "Date" => Time.current.rfc2822,
      "Headers" => headers,
      "Attachments" => []
    }.compact
  end
end
