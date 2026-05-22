module Email
  class ProcessInboundWebhookJob
    include Sidekiq::Job

    sidekiq_options queue: :inbound, retry: 10

    def perform(webhook_event_id)
      webhook_event = WebhookEvent.find(webhook_event_id)
      return if webhook_event.processed?

      Email::InboundProcessor.new(webhook_event).call
    end
  end
end
