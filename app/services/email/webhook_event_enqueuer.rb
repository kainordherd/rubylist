module Email
  class WebhookEventEnqueuer
    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      Email::ProcessPostmarkWebhookJob.perform_async(webhook_event.id)
    end

    private

    attr_reader :webhook_event
  end
end
