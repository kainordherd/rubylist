require "test_helper"

class WebhookEventTest < ActiveSupport::TestCase
  test "process marks event processed after successful yield" do
    event = webhook_event
    yielded = false

    event.process! { yielded = true }

    assert yielded
    assert_predicate event.reload, :processed?
    assert_equal 1, event.processing_attempts
    assert_not_nil event.processed_at
    assert_nil event.last_error
  end

  test "process skips already processed event" do
    event = webhook_event(status: :processed, processed_at: Time.current)
    yielded = false

    event.process! { yielded = true }

    assert_not yielded
    assert_predicate event.reload, :processed?
  end

  test "process skips recently processing event" do
    event = webhook_event(status: :processing)
    yielded = false

    event.process! { yielded = true }

    assert_not yielded
    assert_predicate event.reload, :processing?
  end

  test "process reclaims stale processing event" do
    event = webhook_event
    event.update_columns(status: WebhookEvent.statuses[:processing], updated_at: 1.hour.ago)
    yielded = false

    event.process! { yielded = true }

    assert yielded
    assert_predicate event.reload, :processed?
    assert_equal 1, event.processing_attempts
  end

  private

  def webhook_event(status: :queued, processed_at: nil)
    WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: SecureRandom.uuid,
      payload_digest: SecureRandom.hex(16),
      received_at: Time.current,
      processed_at:,
      status:,
      payload: { "ID" => SecureRandom.uuid },
      headers: {}
    )
  end
end
