module Email
  class ProcessDeliveryWebhookJob
    include Sidekiq::Job

    sidekiq_options queue: :inbound, retry: 10

    def perform(webhook_event_id, kind)
      webhook_event = WebhookEvent.find(webhook_event_id)
      return if webhook_event.processed?

      Email::BounceHandler.new(webhook_event, kind:).call
    end
  end
end
