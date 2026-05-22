module Email
  class Fanout
    def initialize(message)
      @message = message
    end

    def call
      message.discussion_group.active_memberships.find_each do |membership|
        next if sender_recipient?(membership)

        delivery = DeliveryRecord.find_or_create_by!(
          email_message: message,
          discussion_group: message.discussion_group,
          membership:,
          user: membership.user,
          idempotency_key: idempotency_key(membership)
        ) do |record|
          record.recipient_email = membership.user.email
          record.status = :queued
        end

        if Suppression.active.exists?(email: membership.user.email)
          delivery.update!(status: :suppressed, failed_at: Time.current, last_error: "recipient is suppressed")
          membership.mark_undeliverable!(reason: "suppressed")
        elsif should_enqueue?(delivery)
          delivery.update!(metadata: delivery.metadata.merge("delivery_job_enqueued_at" => Time.current.iso8601))
          Email::DeliverMessageToMemberJob.perform_async(delivery.id)
        end
      end
    end

    private

    attr_reader :message

    def sender_recipient?(membership)
      membership.user_id == message.author_id ||
        membership.user.email.to_s.casecmp?(message.from_email.to_s)
    end

    def idempotency_key(membership)
      Digest::SHA256.hexdigest([ message.id, membership.id, membership.user.email ].join(":"))
    end

    def should_enqueue?(delivery)
      delivery.failed? || delivery.queued? && delivery.metadata["delivery_job_enqueued_at"].blank?
    end
  end
end
