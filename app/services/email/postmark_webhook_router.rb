module Email
  class PostmarkWebhookRouter
    DELIVERY_EVENT_TYPES = %w[bounce complaint suppression delivery].freeze

    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      case webhook_event.event_type
      when "inbound"
        Email::InboundProcessor.new(webhook_event).call
      when *DELIVERY_EVENT_TYPES
        Email::BounceHandler.new(webhook_event, kind: webhook_event.event_type).call
      else
        UnknownPostmarkWebhookHandler.new(webhook_event).call
      end
    end

    private

    attr_reader :webhook_event
  end
end
