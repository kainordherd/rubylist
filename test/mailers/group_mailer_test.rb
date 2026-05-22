require "test_helper"

class GroupMailerTest < ActionMailer::TestCase
  test "discussion mail uses list domain from and reply-to with list headers" do
    group = create_group(name: "Engineering")
    sender = create_user(email: "alice@example.com")
    recipient = create_user(email: "bob@example.com")
    sender_membership = group.memberships.create!(user: sender, status: :active, joined_at: Time.current)
    recipient_membership = group.memberships.create!(user: recipient, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: sender,
      membership: sender_membership,
      subject: "Roadmap",
      from_email: sender.email,
      from_name: "Alice",
      body_text: "Plain text body",
      body_digest: Digest::SHA256.hexdigest("Plain text body"),
      received_at: Time.current,
      archived_at: Time.current
    )
    delivery = message.delivery_records.create!(
      discussion_group: group,
      membership: recipient_membership,
      user: recipient,
      recipient_email: recipient.email,
      idempotency_key: SecureRandom.hex(16),
      status: :queued
    )

    mail = GroupMailer.discussion_message(delivery.id, "unsubscribe-token").message

    assert_equal [ group.posting_address ], mail.from
    assert_equal "Alice via Engineering", mail[:from].addrs.first.display_name
    assert_equal [ group.posting_address ], mail.reply_to
    assert_equal "#{group.name} <#{group.list_id}>", mail["List-Id"].value
    assert_equal "<mailto:#{group.posting_address}>", mail["List-Post"].value
    assert_match(/\A<https?:\/\//, mail["List-Unsubscribe"].value)
    assert_includes mail["List-Unsubscribe"].value, "mailto:#{group.command_address("unsubscribe", "unsubscribe-token")}"
    assert_operator mail["List-Unsubscribe"].value.index("http"), :<, mail["List-Unsubscribe"].value.index("mailto:")
    assert_equal Rails.application.config.x.postmark_discussion_message_stream, mail["X-PM-Message-Stream"].value
    assert_equal delivery.id.to_s, mail["X-PM-Metadata-delivery-record-id"].value
    assert_match(/\APlain text body/, mail.body.encoded)
    assert_no_match(/\AFrom:/, mail.body.encoded)
    assert_no_match(/\AGroup:/, mail.body.encoded)
    assert_no_match(/\ASubject:/, mail.body.encoded)
    assert_includes mail.body.encoded, "Archived message:"
  end

  test "membership invitations use notification sender and plain text" do
    group = create_group(name: "Invitations")
    user = create_user(email: "invitee@example.com")
    membership = group.memberships.create!(user:, status: :invited, invited_at: Time.current)

    mail = GroupMailer.membership_invitation(membership).message

    assert_equal [ Mail::Address.new(Rails.application.config.x.notifications_mail_from).address ], mail.from
    assert_equal [ group.posting_address ], mail.reply_to
    assert_equal "text/plain", mail.mime_type
    assert_equal Rails.application.config.x.postmark_system_message_stream, mail["X-PM-Message-Stream"].value
  end
end
