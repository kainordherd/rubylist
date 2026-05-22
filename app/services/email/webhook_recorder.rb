module Email
  class WebhookRecorder
    def initialize(provider:, raw_payload:, request_metadata: {})
      @provider = provider
      @raw_payload = raw_payload.to_s
      @payload = parse_payload
      @event_type = PostmarkWebhookEventDetector.new(payload).call
      @request_metadata = request_metadata.to_h
    end

    def call
      WebhookEvent.find_or_create_by!(provider:, event_type:, event_key:) do |event|
        event.payload = payload
        event.raw_payload = raw_payload
        event.headers = request_metadata
        event.payload_digest = payload_digest
        event.received_at = Time.current
        event.status = :queued
        event.metadata = { "detected_event_type" => event_type }
      end
    end

    private

    attr_reader :provider, :event_type, :payload, :raw_payload, :request_metadata

    def event_key
      explicit_id = payload["ID"].presence || payload["MessageID"].presence || payload["MessageId"].presence
      explicit_id.presence || payload_digest
    end

    def payload_digest
      @payload_digest ||= Digest::SHA256.hexdigest(raw_payload.presence || JSON.generate(payload))
    end

    def parse_payload
      JSON.parse(raw_payload.presence || "{}")
    rescue JSON::ParserError => e
      OperationLog.record!(
        component: "postmark_webhook",
        severity: :warning,
        message: "invalid JSON webhook body",
        metadata: { error: e.message }
      )
      { "_raw_body" => raw_payload, "_json_parse_error" => e.message }
    end
  end
end
