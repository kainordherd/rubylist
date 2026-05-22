module Email
  class UnknownPostmarkWebhookHandler
    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      webhook_event.process! do
        webhook_event.merge_metadata!(
          "handler" => "unknown_postmark_webhook",
          "business_status" => "unknown_event_type"
        )
        OperationLog.record!(
          component: "postmark_webhook",
          severity: :warning,
          message: "unknown Postmark webhook event type",
          metadata: { webhook_event_id: webhook_event.id, event_type: webhook_event.event_type }
        )
      end
    end

    private

    attr_reader :webhook_event
  end
end
