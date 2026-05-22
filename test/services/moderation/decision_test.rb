require "test_helper"

class Moderation::DecisionTest < ActiveSupport::TestCase
  test "approval archives message and enqueues distribution" do
    group = create_group
    moderator = create_user(email: "moderator@example.com", role: :admin)
    message = group.email_messages.create!(
      subject: "Needs review",
      from_email: "sender@example.com",
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      status: :pending_moderation,
      moderation_status: :moderation_pending,
      received_at: Time.current,
      archived_at: Time.current
    )
    record = group.moderation_records.create!(email_message: message, status: :pending)

    Moderation::Decision.new(record:, moderator:, status: :approved, reason: "ok").call

    assert message.reload.archived?
    assert message.moderation_approved?
    assert record.reload.approved?
    assert_equal 1, Email::DistributeMessageJob.jobs.size
  end

  test "duplicate decision is ignored and does not enqueue distribution again" do
    group = create_group
    moderator = create_user(email: "duplicate-moderator@example.com", role: :admin)
    message = group.email_messages.create!(
      subject: "Needs one review",
      from_email: "sender@example.com",
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      status: :pending_moderation,
      moderation_status: :moderation_pending,
      received_at: Time.current,
      archived_at: Time.current
    )
    record = group.moderation_records.create!(email_message: message, status: :pending)

    assert Moderation::Decision.new(record:, moderator:, status: :approved, reason: "ok").call
    assert_not Moderation::Decision.new(record:, moderator:, status: :rejected, reason: "too late").call

    assert record.reload.approved?
    assert message.reload.archived?
    assert message.moderation_approved?
    assert_equal "ok", record.reason
    assert_equal 1, Email::DistributeMessageJob.jobs.size
    assert_equal "duplicate moderation decision ignored", OperationLog.where(component: "moderation").last.message
  end

  test "unsupported decision status raises" do
    group = create_group
    moderator = create_user(email: "invalid-moderator@example.com", role: :admin)
    message = group.email_messages.create!(
      subject: "Needs valid review",
      from_email: "sender@example.com",
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      status: :pending_moderation,
      moderation_status: :moderation_pending,
      received_at: Time.current,
      archived_at: Time.current
    )
    record = group.moderation_records.create!(email_message: message, status: :pending)

    assert_raises(ArgumentError) do
      Moderation::Decision.new(record:, moderator:, status: :deferred, reason: "wait").call
    end

    assert record.reload.pending?
  end
end
