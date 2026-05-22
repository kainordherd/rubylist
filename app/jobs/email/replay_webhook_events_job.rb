module Email
  class ReplayWebhookEventsJob
    include Sidekiq::Job

    DEFAULT_LIMIT = 500

    sidekiq_options queue: :maintenance, retry: 3

    def perform(limit = DEFAULT_LIMIT)
      enqueued_count = 0

      WebhookEvent.recoverable_for_enqueue.order(received_at: :asc, id: :asc).limit(sanitized_limit(limit)).find_each do |event|
        next unless prepare_event_for_enqueue(event)

        enqueued_count += 1 if Email::WebhookEventEnqueuer.new(event).call.present?
      end

      OperationLog.record!(
        component: "webhook_recovery",
        message: "webhook replay enqueued",
        metadata: { enqueued_count:, limit: sanitized_limit(limit) }
      )
    end

    private

    def prepare_event_for_enqueue(event)
      event.with_lock do
        event.reload
        next false unless event.recoverable_for_enqueue?

        event.requeue!
        true
      end
    end

    def sanitized_limit(limit)
      limit.to_i.clamp(1, 5_000)
    end
  end
end
