require "test_helper"

class AdminWebhookEventsTest < ActionDispatch::IntegrationTest
  test "admin can inspect and replay webhook events" do
    admin = create_user(email: "webhook-admin@example.com", role: :admin)
    sign_in_as(admin)
    event = WebhookEvent.create!(
      provider: "postmark",
      event_type: "inbound",
      event_key: SecureRandom.uuid,
      payload_digest: SecureRandom.hex(16),
      received_at: Time.current,
      status: :failed,
      last_error: "processing failed",
      payload: { "ID" => SecureRandom.uuid },
      headers: {}
    )

    get admin_webhook_events_path(status: "failed")

    assert_response :success
    assert_includes response.body, event.event_key
    assert_includes response.body, "processing failed"

    assert_difference -> { Email::ProcessPostmarkWebhookJob.jobs.size }, 1 do
      assert_difference -> { AuditLog.where(action: "webhook_event.replay").count }, 1 do
        patch replay_admin_webhook_event_path(event)
      end
    end

    assert_redirected_to admin_webhook_events_path
    assert_predicate event.reload, :queued?
  end
end
