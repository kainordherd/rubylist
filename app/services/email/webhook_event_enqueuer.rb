module Email
  class WebhookEventEnqueuer
    DELIVERY_EVENT_TYPES = %w[bounce complaint suppression delivery].freeze

    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      case webhook_event.event_type
      when "inbound"
        Email::ProcessInboundWebhookJob.perform_async(webhook_event.id)
      when *DELIVERY_EVENT_TYPES
        Email::ProcessDeliveryWebhookJob.perform_async(webhook_event.id, webhook_event.event_type)
      else
        OperationLog.record!(
          component: "webhook_recovery",
          severity: :warning,
          message: "unknown webhook event type",
          metadata: { webhook_event_id: webhook_event.id, event_type: webhook_event.event_type }
        )
        nil
      end
    end

    private

    attr_reader :webhook_event
  end
end
