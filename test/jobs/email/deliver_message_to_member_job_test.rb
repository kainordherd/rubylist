require "test_helper"

class Email::DeliverMessageToMemberJobTest < ActiveSupport::TestCase
  test "records Postmark response message id after successful handoff" do
    delivery = create_delivery_record
    mail = postmark_mail(
      postmark_response: { "MessageID" => "pm-123", "ErrorCode" => 0 },
      delivered: true
    )

    with_discussion_message(message_delivery(mail)) do
      Email::DeliverMessageToMemberJob.new.perform(delivery.id)
    end

    delivery.reload
    assert_predicate delivery, :submitted?
    assert_equal 1, delivery.attempts
    assert_equal "pm-123", delivery.postmark_message_id
    assert_equal "pm-123", delivery.metadata.dig("postmark_response", "MessageID")
    assert_equal mail.message_id, delivery.metadata.dig("postmark_response", "rfc_message_id")
    assert_equal true, delivery.metadata.dig("postmark_response", "postmark_delivered")
  end

  test "records warning when successful handoff has no provider message id" do
    delivery = create_delivery_record
    mail = postmark_mail(postmark_response: {}, delivered: true)

    assert_difference -> { OperationLog.where(component: "outbound_email", severity: :warning).count }, 1 do
      with_discussion_message(message_delivery(mail)) do
        Email::DeliverMessageToMemberJob.new.perform(delivery.id)
      end
    end

    delivery.reload
    assert_predicate delivery, :submitted?
    assert_nil delivery.postmark_message_id
    assert_equal "submitted delivery missing Postmark message id", OperationLog.order(:created_at).last.message
  end

  test "skips a recent claimed delivery attempt" do
    delivery = create_delivery_record
    delivery.update!(status: :delivering, attempts: 1)

    with_discussion_message(->(*) { flunk "mail should not be sent" }) do
      Email::DeliverMessageToMemberJob.new.perform(delivery.id)
    end

    delivery.reload
    assert_predicate delivery, :delivering?
    assert_equal 1, delivery.attempts
    assert_empty ActionMailer::Base.deliveries
  end

  private

  def with_discussion_message(replacement)
    original = GroupMailer.method(:discussion_message)
    GroupMailer.define_singleton_method(:discussion_message) do |*args|
      replacement.respond_to?(:call) ? replacement.call(*args) : replacement
    end
    yield
  ensure
    GroupMailer.define_singleton_method(:discussion_message, original)
  end

  def create_delivery_record(status: :queued)
    group = create_group(name: "Delivery Job", posting_address: "delivery-job@example.com")
    user = create_user(email: "delivery-job-recipient@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    message = group.email_messages.create!(
      author: user,
      subject: "Delivery job",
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
      status:
    )
  end

  def postmark_mail(postmark_response:, delivered:)
    Mail.new.tap do |mail|
      mail.message_id = "<#{SecureRandom.uuid}@example.com>"
      mail.postmark_response = postmark_response
      mail.delivered = delivered
    end
  end

  def message_delivery(mail)
    Struct.new(:mail) do
      def deliver_now
        mail
      end
    end.new(mail)
  end
end
