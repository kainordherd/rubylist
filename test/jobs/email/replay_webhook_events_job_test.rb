require "test_helper"

class Email::ReplayWebhookEventsJobTest < ActiveSupport::TestCase
  test "replays failed inbound webhook events from durable payload records" do
    event = webhook_event(status: :failed, last_error: "boom", event_type: "inbound")

    assert_difference -> { Email::ProcessPostmarkWebhookJob.jobs.size }, 1 do
      assert_difference -> { OperationLog.where(component: "webhook_recovery").count }, 1 do
        Email::ReplayWebhookEventsJob.new.perform
      end
    end

    event.reload
    assert_predicate event, :queued?
    assert_nil event.last_error
  end

  test "replays stale processing delivery webhook events" do
    event = webhook_event(status: :queued, event_type: "bounce")
    event.update_columns(status: WebhookEvent.statuses.fetch("processing"), updated_at: 1.hour.ago)

    assert_difference -> { Email::ProcessPostmarkWebhookJob.jobs.size }, 1 do
      Email::ReplayWebhookEventsJob.new.perform
    end

    event.reload
    assert_predicate event, :queued?
  end

  test "does not replay processed webhook events in bulk recovery" do
    webhook_event(status: :processed, processed_at: Time.current, event_type: "inbound")

    assert_no_difference -> { Email::ProcessPostmarkWebhookJob.jobs.size } do
      Email::ReplayWebhookEventsJob.new.perform
    end
  end

  private

  def webhook_event(status:, event_type:, processed_at: nil, last_error: nil)
    WebhookEvent.create!(
      provider: "postmark",
      event_type:,
      event_key: SecureRandom.uuid,
      payload_digest: SecureRandom.hex(16),
      received_at: Time.current,
      processed_at:,
      status:,
      last_error:,
      payload: { "ID" => SecureRandom.uuid },
      headers: {}
    )
  end
end
