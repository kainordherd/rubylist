module Email
  class BounceHandler
    def initialize(webhook_event, kind:)
      @webhook_event = webhook_event
      @kind = kind.to_s
    end

    def call
      webhook_event.process! do
        delivery = find_delivery
        unless delivery
          OperationLog.record!(
            component: "postmark_webhook",
            severity: :warning,
            message: "delivery record not found for Postmark event",
            metadata: { event_id: webhook_event.id, kind:, postmark_message_id: postmark_message_id }
          )
          next
        end

        apply_delivery_state(delivery)
      end
    end

    private

    attr_reader :webhook_event, :kind

    def payload
      webhook_event.payload
    end

    def postmark_message_id
      payload["MessageID"].presence || payload["MessageId"].presence
    end

    def recipient_email
      payload["Email"].to_s.downcase
    end

    def find_delivery
      return DeliveryRecord.find_by(id: metadata_delivery_record_id) if metadata_delivery_record_id.present?
      return DeliveryRecord.find_by(postmark_message_id:) if postmark_message_id.present?

      nil
    end

    def apply_delivery_state(delivery)
      delivery.postmark_message_id = postmark_message_id if postmark_message_id.present?
      case kind
      when "bounce"
        delivery.update!(status: :bounced, failed_at: Time.current, last_error: payload["Description"].to_s, metadata: delivery.metadata.merge("bounce" => payload))
        delivery.membership.increment!(:bounce_count)
        if hard_bounce?
          delivery.membership.mark_undeliverable!(reason: "bounced", event_at: event_time)
          upsert_suppression(:hard_bounce)
        end
      when "complaint"
        delivery.update!(status: :complained, failed_at: Time.current, last_error: "spam complaint", metadata: delivery.metadata.merge("complaint" => payload))
        delivery.membership.increment!(:complaint_count)
        delivery.membership.pause_delivery!(reason: "complained", event_at: event_time)
        upsert_suppression(:spam_complaint)
      when "suppression"
        delivery.update!(status: :suppressed, failed_at: Time.current, last_error: "recipient suppressed", metadata: delivery.metadata.merge("suppression" => payload))
        delivery.membership.mark_undeliverable!(reason: "suppressed", event_at: event_time)
        upsert_suppression(:postmark_suppression)
      when "delivery"
        delivery.update!(status: :delivered, delivered_at: Time.current, metadata: delivery.metadata.merge("delivery" => payload))
      else
        OperationLog.record!(
          component: "postmark_webhook",
          severity: :warning,
          message: "unknown delivery event kind",
          metadata: { delivery_record_id: delivery.id, kind: }
        )
      end
      OperationLog.record!(
        component: "postmark_webhook",
        message: "delivery event applied",
        metadata: { delivery_record_id: delivery.id, kind:, recipient_email: delivery.recipient_email }
      )
    end

    def upsert_suppression(reason)
      suppression = Suppression.find_or_initialize_by(email: recipient_email, status: :active)
      suppression.reason = reason
      suppression.source = "postmark"
      suppression.postmark_record_id = payload["ID"].to_s
      suppression.occurred_at = event_time
      suppression.details = payload
      suppression.save!
    end

    def hard_bounce?
      payload["Type"].to_s.match?(/HardBounce|SpamComplaint|Blocked|SMTPApiError/i) ||
        payload["TypeCode"].to_i.between?(1, 4)
    end

    def event_time
      Time.zone.parse(payload["BouncedAt"].to_s.presence || payload["ReceivedAt"].to_s.presence || payload["DeliveredAt"].to_s.presence || Time.current.to_s)
    rescue ArgumentError
      Time.current
    end

    def metadata_delivery_record_id
      metadata = payload["Metadata"].presence || {}
      metadata["delivery_record_id"].presence || metadata["delivery-record-id"].presence
    end
  end
end
