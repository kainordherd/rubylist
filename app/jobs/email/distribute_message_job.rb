module Email
  class DistributeMessageJob
    include Sidekiq::Job

    sidekiq_options queue: :outbound, retry: 10

    def perform(email_message_id)
      message = EmailMessage.find(email_message_id)
      return if message.pending_moderation? || message.rejected?

      message.with_lock do
        return if message.distributed?

        message.update!(status: :distributing) unless message.distributing?
      end

      Email::Fanout.new(message).call
      message.update!(status: :distributed)
      AuditLog.record!(
        action: "email.distributed",
        actor: message.author,
        auditable: message,
        metadata: { delivery_records_count: message.delivery_records.count }
      )
    end
  end
end
