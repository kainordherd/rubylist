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
    post webhooks_postmark_path, params: "{}"

    assert_response :unauthorized
  end

  test "records authenticated inbound webhook and enqueues unified processing" do
    raw_payload = { "RecordType" => "Inbound", "ID" => "postmark-inbound-1", "MessageID" => "<m@example.com>" }.to_json

    post webhooks_postmark_path,
      params: raw_payload,
      headers: { "Authorization" => "Bearer test-token", "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "postmark", event.provider
    assert_equal "inbound", event.event_type
    assert_equal raw_payload, event.raw_payload
    assert_equal "Inbound", event.payload["RecordType"]
    assert_equal 1, Email::ProcessPostmarkWebhookJob.jobs.size
  end

  test "records malformed authenticated payloads as unknown events" do
    post webhooks_postmark_path,
      params: "not-json",
      headers: { "Authorization" => "Bearer test-token", "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "unknown", event.event_type
    assert_equal "not-json", event.raw_payload
    assert_equal "not-json", event.payload["_raw_body"]
    assert_equal 1, Email::ProcessPostmarkWebhookJob.jobs.size
  end
end
