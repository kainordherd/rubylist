module Email
  class WebhookRecorder
    def initialize(provider:, event_type:, payload:, headers: {})
      @provider = provider
      @event_type = event_type
      @payload = payload.to_h
      @headers = headers.to_h
    end

    def call
      WebhookEvent.find_or_create_by!(provider:, event_type:, event_key:) do |event|
        event.payload = payload
        event.headers = headers
        event.payload_digest = payload_digest
        event.received_at = Time.current
        event.status = :queued
      end
    end

    private

    attr_reader :provider, :event_type, :payload, :headers

    def event_key
      explicit_id = payload["ID"].presence || payload["MessageID"].presence || payload["MessageId"].presence
      explicit_id.presence || payload_digest
    end

    def payload_digest
      @payload_digest ||= Digest::SHA256.hexdigest(JSON.generate(payload))
    end
  end
end
