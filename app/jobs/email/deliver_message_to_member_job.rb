module Email
  class DeliverMessageToMemberJob
    include Sidekiq::Job

    sidekiq_options queue: :outbound, retry: 10

    def perform(delivery_record_id)
      delivery = DeliveryRecord.find(delivery_record_id)
      return unless delivery.claim_for_delivery!

      if Suppression.active.exists?(email: delivery.recipient_email)
        delivery.update!(status: :suppressed, failed_at: Time.current, last_error: "recipient is suppressed")
        delivery.membership.mark_undeliverable!(reason: "suppressed")
        return
      end

      _token_record, raw_token = Email::UnsubscribeTokenIssuer.new(
        membership: delivery.membership,
        delivery_record: delivery
      ).call

      mail = GroupMailer.discussion_message(delivery.id, raw_token).deliver_now
      mark_delivery_submitted!(delivery, mail)
    rescue StandardError => e
      delivery&.mark_failed!(e)
      raise if delivery&.reload&.retryable?

      OperationLog.record!(
        component: "outbound_email",
        severity: :error,
        message: "delivery retry exhausted",
        metadata: { delivery_record_id:, error: "#{e.class}: #{e.message}" }
      )
    end

    private

    def mark_delivery_submitted!(delivery, mail)
      postmark_response = normalized_postmark_response(mail)
      postmark_message_id = postmark_response["MessageID"].presence || mail["X-PM-Message-Id"]&.value.to_s.presence
      delivery.mark_submitted!(
        postmark_message_id:,
        response_metadata: postmark_response.merge(
          "rfc_message_id" => mail.message_id,
          "postmark_delivered" => mail.respond_to?(:delivered?) ? mail.delivered? : nil
        ).compact
      )
      return if postmark_message_id.present?

      OperationLog.record!(
        component: "outbound_email",
        severity: :warning,
        message: "submitted delivery missing Postmark message id",
        metadata: { delivery_record_id: delivery.id, rfc_message_id: mail.message_id }
      )
    end

    def normalized_postmark_response(mail)
      return {} unless mail.respond_to?(:postmark_response)

      mail.postmark_response.to_h.stringify_keys
    end
  end
end
