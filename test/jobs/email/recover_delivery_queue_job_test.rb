require "test_helper"

class Email::RecoverDeliveryQueueJobTest < ActiveSupport::TestCase
  test "requeues durable queued delivery records after queue loss" do
    delivery = create_delivery_record(
      status: :queued,
      metadata: { "delivery_job_enqueued_at" => 2.hours.ago.iso8601 }
    )

    assert_difference -> { Email::DeliverMessageToMemberJob.jobs.size }, 1 do
      assert_difference -> { OperationLog.where(component: "delivery_recovery").count }, 1 do
        Email::RecoverDeliveryQueueJob.new.perform
      end
    end

    delivery.reload
    assert_predicate delivery, :queued?
    assert_nil delivery.metadata["delivery_job_enqueued_at"]
    assert delivery.metadata["delivery_recovery_enqueued_at"].present?
  end

  test "does not requeue exhausted delivery records" do
    create_delivery_record(status: :failed, attempts: DeliveryRecord::MAX_ATTEMPTS)

    assert_no_difference -> { Email::DeliverMessageToMemberJob.jobs.size } do
      Email::RecoverDeliveryQueueJob.new.perform
    end
  end

  private

  def create_delivery_record(status:, attempts: 0, metadata: {})
    group = create_group(name: "Recover Delivery", posting_address: "recover-delivery@example.com")
    user = create_user(email: "recover-delivery-recipient@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: user,
      subject: "Recover delivery",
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
      status:,
      attempts:,
      metadata:
    )
  end
end
