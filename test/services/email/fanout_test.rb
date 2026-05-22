require "test_helper"

class Email::FanoutTest < ActiveSupport::TestCase
  test "creates one idempotent delivery per active deliverable member" do
    group = create_group
    sender = create_user(email: "sender@example.com")
    recipient = create_user(email: "recipient@example.com")
    group.memberships.create!(user: sender, status: :active, joined_at: Time.current)
    group.memberships.create!(user: recipient, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: sender,
      subject: "Topic",
      from_email: sender.email,
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      received_at: Time.current,
      archived_at: Time.current
    )

    2.times { Email::Fanout.new(message).call }

    assert_equal 2, message.delivery_records.count
    assert_equal 2, Email::DeliverMessageToMemberJob.jobs.size
  end

  test "manual requeue clears stale enqueue marker" do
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
      idempotency_key: "manual",
      status: :retry_exhausted,
      last_error: "boom",
      metadata: { "delivery_job_enqueued_at" => 1.hour.ago.iso8601 }
    )

    delivery.requeue!

    assert delivery.queued?
    assert_nil delivery.last_error
    assert_nil delivery.metadata["delivery_job_enqueued_at"]
  end
end
