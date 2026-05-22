require "test_helper"

class PostmarkWebhooksTest < ActionDispatch::IntegrationTest
  POSTMARK_WEBHOOK_ENV_KEYS = %w[
    POSTMARK_WEBHOOK_VERIFY_IP
    POSTMARK_WEBHOOK_IP_HEADER
    POSTMARK_WEBHOOK_TOKEN
    POSTMARK_WEBHOOK_USERNAME
    POSTMARK_WEBHOOK_PASSWORD
  ].freeze

  setup do
    @old_postmark_webhook_env = POSTMARK_WEBHOOK_ENV_KEYS.index_with { |key| ENV[key] }
    POSTMARK_WEBHOOK_ENV_KEYS.each { |key| ENV.delete(key) }
  end

  teardown do
    @old_postmark_webhook_env.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
  end

  test "records webhook without verification by default" do
    raw_payload = { "RecordType" => "Inbound", "ID" => "postmark-inbound-default", "MessageID" => "<default@example.com>" }.to_json

    post webhooks_postmark_path,
      params: raw_payload,
      headers: { "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "postmark", event.provider
    assert_equal "inbound", event.event_type
    assert_equal raw_payload, event.raw_payload
  end

  test "records webhook from allowed source IP when verification is enabled" do
    ENV["POSTMARK_WEBHOOK_VERIFY_IP"] = "true"
    raw_payload = { "RecordType" => "Inbound", "ID" => "postmark-inbound-remote-ip", "MessageID" => "<remote-ip@example.com>" }.to_json

    post webhooks_postmark_path,
      params: raw_payload,
      headers: { "REMOTE_ADDR" => "50.31.156.6", "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "postmark", event.provider
    assert_equal "inbound", event.event_type
    assert_equal raw_payload, event.raw_payload
    assert_equal 1, Email::ProcessPostmarkWebhookJob.jobs.size
  end

  test "records webhook from configured allowed source IP header when verification is enabled" do
    ENV["POSTMARK_WEBHOOK_VERIFY_IP"] = "true"
    ENV["POSTMARK_WEBHOOK_IP_HEADER"] = "CF-Connecting-IP"
    raw_payload = { "RecordType" => "Inbound", "ID" => "postmark-inbound-allowed", "MessageID" => "<allowed@example.com>" }.to_json

    post webhooks_postmark_path,
      params: raw_payload,
      headers: { "CF-Connecting-IP" => "3.134.147.250", "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "postmark", event.provider
    assert_equal "inbound", event.event_type
    assert_equal raw_payload, event.raw_payload
    assert_equal "Inbound", event.payload["RecordType"]
    assert_equal 1, Email::ProcessPostmarkWebhookJob.jobs.size
  end

  test "rejects webhook from disallowed source IP when verification is enabled" do
    ENV["POSTMARK_WEBHOOK_VERIFY_IP"] = "true"
    ENV["POSTMARK_WEBHOOK_IP_HEADER"] = "CF-Connecting-IP"
    ENV["POSTMARK_WEBHOOK_TOKEN"] = "ignored-token"

    post webhooks_postmark_path,
      params: "{}",
      headers: {
        "Authorization" => "Bearer ignored-token",
        "CF-Connecting-IP" => "203.0.113.12",
        "Content-Type" => "application/json"
      }

    assert_response :unauthorized
    assert_equal 0, WebhookEvent.count
    assert_equal 0, Email::ProcessPostmarkWebhookJob.jobs.size
  end

  test "records malformed payloads when verification is disabled" do
    post webhooks_postmark_path,
      params: "not-json",
      headers: { "Content-Type" => "application/json" }

    assert_response :ok
    event = WebhookEvent.sole
    assert_equal "unknown", event.event_type
    assert_equal "not-json", event.raw_payload
    assert_equal "not-json", event.payload["_raw_body"]
    assert_equal 1, Email::ProcessPostmarkWebhookJob.jobs.size
  end
end
