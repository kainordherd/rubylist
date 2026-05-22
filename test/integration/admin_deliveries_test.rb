require "test_helper"

class AdminDeliveriesTest < ActionDispatch::IntegrationTest
  test "admin can list delivery records" do
    admin = create_user(email: "delivery-admin@example.com", role: :admin)
    delivery = create_delivery_record(status: :failed, last_error: "postmark timeout")
    sign_in_as(admin)

    get admin_deliveries_path

    assert_response :success
    assert_includes response.body, delivery.recipient_email
    assert_includes response.body, "postmark timeout"
  end

  test "admin retry resets attempts and enqueues delivery job" do
    admin = create_user(email: "retry-admin@example.com", role: :admin)
    delivery = create_delivery_record(status: :retry_exhausted, attempts: DeliveryRecord::MAX_ATTEMPTS, last_error: "exhausted")
    sign_in_as(admin)

    assert_difference -> { Email::DeliverMessageToMemberJob.jobs.size }, 1 do
      patch retry_admin_delivery_path(delivery)
    end

    delivery.reload
    assert_redirected_to admin_deliveries_path
    assert_predicate delivery, :queued?
    assert_equal 0, delivery.attempts
    assert_nil delivery.last_error
    assert AuditLog.where(action: "delivery.retry", auditable: delivery).exists?
  end

  private

  def create_delivery_record(status:, attempts: 0, last_error: nil)
    group = create_group(name: "Delivery Ops", posting_address: "delivery-ops@example.com")
    user = create_user(email: "delivery-recipient@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: user,
      subject: "Delivery status",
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
      last_error:
    )
  end
end
