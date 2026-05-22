module Email
  class RecoverDeliveryQueueJob
    include Sidekiq::Job

    DEFAULT_LIMIT = 500

    sidekiq_options queue: :maintenance, retry: 3

    def perform(limit = DEFAULT_LIMIT)
      enqueued_count = 0
      now = Time.current

      DeliveryRecord.recoverable_for_enqueue.order(updated_at: :asc, id: :asc).limit(sanitized_limit(limit)).find_each do |delivery|
        next unless prepare_delivery_for_enqueue(delivery, now)

        Email::DeliverMessageToMemberJob.perform_async(delivery.id)
        enqueued_count += 1
      end

      OperationLog.record!(
        component: "delivery_recovery",
        message: "delivery recovery enqueued",
        metadata: { enqueued_count:, limit: sanitized_limit(limit) }
      )
    end

    private

    def prepare_delivery_for_enqueue(delivery, now)
      delivery.with_lock do
        delivery.reload
        next false unless delivery.recoverable_for_enqueue?

        delivery.update!(
          status: :queued,
          failed_at: nil,
          next_attempt_at: nil,
          last_error: nil,
          metadata: delivery.metadata
            .except("delivery_job_enqueued_at")
            .merge("delivery_recovery_enqueued_at" => now.iso8601)
        )
        true
      end
    end

    def sanitized_limit(limit)
      limit.to_i.clamp(1, 5_000)
    end
  end
end
