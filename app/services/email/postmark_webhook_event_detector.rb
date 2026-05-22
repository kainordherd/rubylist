module Email
  class PostmarkWebhookEventDetector
    def initialize(payload)
      @payload = payload.to_h
    end

    def call
      return "inbound" if inbound_payload?

      case record_type
      when "bounce"
        "bounce"
      when "delivery"
        "delivery"
      when "spamcomplaint", "spam_complaint", "complaint"
        "complaint"
      when "suppression", "subscriptionchange", "subscription_change"
        "suppression"
      else
        fallback_event_type
      end
    end

    private

    attr_reader :payload

    def record_type
      payload["RecordType"].to_s.delete(" -").underscore
    end

    def inbound_payload?
      record_type == "inbound" ||
        payload.key?("FromFull") && payload.key?("ToFull") ||
        payload.key?("TextBody") && payload.key?("MailboxHash")
    end

    def fallback_event_type
      return "bounce" if payload.key?("BouncedAt")
      return "delivery" if payload.key?("DeliveredAt")
      return "complaint" if payload["Type"].to_s.match?(/spam.?complaint/i)

      "unknown"
    end
  end
end
