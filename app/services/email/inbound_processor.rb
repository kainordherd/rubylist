module Email
  class InboundProcessor
    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      webhook_event.process! do
        parsed = InboundParser.new(webhook_event.payload).call
        group = GroupAddressResolver.new(parsed.to_addresses + parsed.cc_addresses).call
        unless group
          OperationLog.record!(
            component: "inbound_email",
            severity: :warning,
            message: "no active discussion group for inbound recipients",
            metadata: { webhook_event_id: webhook_event.id, to_addresses: parsed.to_addresses, cc_addresses: parsed.cc_addresses }
          )
          next
        end

        rejection = LoopGuard.new(parsed, group:).rejection
        if rejection
          archive_rejection(parsed, group:, reason: rejection.reason)
          next
        end

        authorization = SenderAuthorizer.new(parsed, group:).call
        unless authorization.allowed
          archive_rejection(parsed, group:, reason: authorization.reason, authorization:)
          next
        end

        message = archive_message(parsed, group:, authorization:)
        if authorization.moderation_required
          create_moderation_record(message, authorization)
        else
          Email::DistributeMessageJob.perform_async(message.id)
        end
      end
    end

    private

    attr_reader :webhook_event

    def archive_message(parsed, group:, authorization:)
      ActiveRecord::Base.transaction do
        resolver = ThreadResolver.new(parsed, group:)
        thread = resolver.call
        message = group.email_messages.create!(
          message_thread: thread,
          author: authorization.user,
          membership: authorization.membership,
          postmark_inbound_id: parsed.postmark_inbound_id,
          message_id: archived_message_id(parsed),
          subject: parsed.subject,
          from_email: parsed.from_email,
          from_name: parsed.from_name,
          reply_to_email: parsed.reply_to_email,
          to_addresses: parsed.to_addresses,
          cc_addresses: parsed.cc_addresses,
          references_header: parsed.references,
          in_reply_to: parsed.in_reply_to,
          body_text: parsed.body_text,
          body_digest: Digest::SHA256.hexdigest(parsed.body_text),
          status: authorization.moderation_required ? :pending_moderation : :archived,
          moderation_status: authorization.moderation_required ? :moderation_pending : :moderation_not_required,
          received_at: parsed.received_at,
          archived_at: Time.current,
          raw_headers: parsed.raw_headers,
          metadata: { "webhook_event_id" => webhook_event.id }
        )
        AttachmentStore.new(message, parsed.attachments).call
        thread.touch_from_message!(message)
        AuditLog.record!(
          action: "email.archived",
          actor: authorization.user,
          auditable: message,
          metadata: { discussion_group_id: group.id, moderation_required: authorization.moderation_required }
        )
        message
      end
    rescue ActiveRecord::RecordNotUnique
      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "duplicate inbound message ignored",
        metadata: { postmark_inbound_id: parsed.postmark_inbound_id, message_id: parsed.message_id }
      )
      EmailMessage.find_by(postmark_inbound_id: parsed.postmark_inbound_id) || EmailMessage.find_by(message_id: parsed.message_id)
    end

    def archive_rejection(parsed, group:, reason:, authorization: nil)
      group.email_messages.find_or_create_by!(postmark_inbound_id: parsed.postmark_inbound_id.presence || "rejected-#{SecureRandom.uuid}") do |message|
        message.author = authorization&.user
        message.membership = authorization&.membership
        message.message_id = rejection_message_id(parsed)
        message.subject = parsed.subject
        message.from_email = parsed.from_email.presence || "unknown@example.invalid"
        message.from_name = parsed.from_name
        message.reply_to_email = parsed.reply_to_email
        message.to_addresses = parsed.to_addresses
        message.cc_addresses = parsed.cc_addresses
        message.references_header = parsed.references
        message.in_reply_to = parsed.in_reply_to
        message.body_text = parsed.body_text.presence || "(empty message)"
        message.body_digest = Digest::SHA256.hexdigest(message.body_text)
        message.status = :rejected
        message.moderation_status = :moderation_rejected
        message.loop_detected = reason.include?("auto") || reason.include?("list")
        message.auto_submitted = parsed.auto_submitted
        message.received_at = parsed.received_at
        message.archived_at = Time.current
        message.raw_headers = parsed.raw_headers
        message.metadata = {
          "webhook_event_id" => webhook_event.id,
          "rejection_reason" => reason,
          "original_message_id" => parsed.message_id
        }.compact
      end

      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "inbound message rejected",
        metadata: { group_id: group.id, reason:, from_email: parsed.from_email }
      )
    end

    def create_moderation_record(message, authorization)
      ModerationRecord.find_or_create_by!(discussion_group: message.discussion_group, email_message: message) do |record|
        record.membership = authorization.membership
        record.status = :pending
        record.reason = authorization.reason
      end
      OperationLog.record!(
        component: "moderation",
        message: "message queued for moderation",
        metadata: { email_message_id: message.id, discussion_group_id: message.discussion_group_id }
      )
    end

    def archived_message_id(parsed)
      parsed.message_id.presence || "<rubylist-#{SecureRandom.uuid}@#{Rails.application.config.x.mail_domain}>"
    end

    def rejection_message_id(parsed)
      return archived_message_id(parsed) unless duplicate_message_id?(parsed.message_id)

      "<rubylist-rejected-#{SecureRandom.uuid}@#{Rails.application.config.x.mail_domain}>"
    end

    def duplicate_message_id?(message_id)
      message_id.present? && EmailMessage.exists?(message_id:)
    end
  end
end
