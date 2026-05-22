require "test_helper"

class PostmarkWebhooksTest < ActionDispatch::IntegrationTest
  setup do
    @old_token = ENV["POSTMARK_WEBHOOK_TOKEN"]
    ENV["POSTMARK_WEBHOOK_TOKEN"] = "test-token"
  end

  teardown do
    ENV["POSTMARK_WEBHOOK_TOKEN"] = @old_token
  end

  test "rejects webhook without credentials" do
    post webhooks_postmark_inbound_path, params: "{}"

    assert_response :unauthorized
  end

  test "records authenticated inbound webhook and enqueues processing" do
    post webhooks_postmark_inbound_path,
      params: { "ID" => "postmark-inbound-1", "MessageID" => "<m@example.com>" }.to_json,
      headers: { "Authorization" => "Bearer test-token", "Content-Type" => "application/json" }

    assert_response :accepted
    event = WebhookEvent.sole
    assert_equal "postmark", event.provider
    assert_equal "inbound", event.event_type
    assert_equal 1, Email::ProcessInboundWebhookJob.jobs.size
  end
end
