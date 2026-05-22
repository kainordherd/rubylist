require "test_helper"

class Email::UnsubscribeTokenIssuerTest < ActiveSupport::TestCase
  test "new delivery token expires prior unused delivery token" do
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
    delivery = message.delivery_records.create!(
      discussion_group: group,
      membership:,
      user:,
      recipient_email: user.email,
      idempotency_key: SecureRandom.hex(16),
      status: :queued
    )
    old_token, = Email::UnsubscribeTokenIssuer.new(membership:, delivery_record: delivery).call

    new_token, raw = Email::UnsubscribeTokenIssuer.new(membership:, delivery_record: delivery).call

    assert old_token.reload.expired?
    assert new_token.usable?
    assert Auth::Secrets.secure_compare(raw, new_token.token_digest)
  end
end
