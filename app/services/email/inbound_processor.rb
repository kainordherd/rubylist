module Email
  class InboundProcessor
    def initialize(webhook_event)
      @webhook_event = webhook_event
    end

    def call
      webhook_event.process! do
        parsed = InboundParser.new(webhook_event.payload).call
        route = InboundEmailRouter.new(parsed).call
        record_route!(route)

        case route.kind
        when :post
          process_post(parsed, route.group)
        when :multiple_groups
          process_multiple_groups(parsed, route)
        when :unsubscribe
          process_unsubscribe(parsed, route)
        when :moderation
          process_moderation_command(parsed, route)
        else
          process_unknown_route(parsed, route)
        end
      end
    end

    private

    attr_reader :webhook_event

    def process_post(parsed, group)
      rejection = LoopGuard.new(parsed, group:).rejection
      if rejection
        record_business_status!("rejected", reason: rejection.reason)
        archive_rejection(parsed, group:, reason: rejection.reason)
        return
      end

      authorization = SenderAuthorizer.new(parsed, group:).call
      unless authorization.allowed
        record_business_status!("rejected", reason: authorization.reason)
        archive_rejection(parsed, group:, reason: authorization.reason, authorization:)
        return
      end

      message = archive_message(parsed, group:, authorization:)
      if authorization.moderation_required
        record_business_status!("held_for_moderation", reason: authorization.reason)
        create_moderation_record(message, authorization)
      else
        record_business_status!("accepted", reason: "queued for distribution")
        Email::DistributeMessageJob.perform_async(message.id)
      end
    end

    def process_multiple_groups(parsed, route)
      record_business_status!("rejected", reason: route.reason)
      archive_rejection(parsed, group: route.group, reason: route.reason, metadata: route_metadata(route))
      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "inbound message addressed to multiple discussion groups",
        metadata: route_metadata(route).merge(webhook_event_id: webhook_event.id)
      )
    end

    def process_unsubscribe(parsed, route)
      token = unsubscribe_token_for(parsed, route)
      unless token
        record_business_status!("rejected", reason: "unsubscribe token is invalid")
        OperationLog.record!(
          component: "inbound_email",
          severity: :warning,
          message: "email unsubscribe command rejected",
          metadata: route_metadata(route).merge(webhook_event_id: webhook_event.id, from_email: parsed.from_email)
        )
        return
      end

      ActiveRecord::Base.transaction do
        token.use!(ip: nil, user_agent: "email unsubscribe command")
        token.membership.update!(
          status: :left,
          delivery_enabled: false,
          left_at: Time.current,
          last_delivery_status: "left by email command",
          last_delivery_event_at: Time.current
        )
      end
      record_business_status!("unsubscribe_processed", reason: route.reason)
      webhook_event.merge_related_records!(
        "discussion_group_id" => route.group.id,
        "membership_id" => token.membership.id,
        "user_id" => token.membership.user_id,
        "unsubscribe_token_id" => token.id
      )
      OperationLog.record!(
        component: "inbound_email",
        message: "email unsubscribe command processed",
        metadata: { webhook_event_id: webhook_event.id, discussion_group_id: route.group.id, membership_id: token.membership.id }
      )
    end

    def process_moderation_command(parsed, route)
      record_business_status!("unsupported", reason: "email moderation commands are not supported")
      webhook_event.merge_related_records!("discussion_group_id" => route.group.id)
      OperationLog.record!(
        component: "moderation",
        severity: :warning,
        message: "email moderation command is unsupported",
        metadata: route_metadata(route).merge(webhook_event_id: webhook_event.id, from_email: parsed.from_email)
      )
    end

    def unsubscribe_token_for(parsed, route)
      return nil if route.token.blank?

      token = UnsubscribeToken.list_unsubscribe.find_by(token_digest: Auth::Secrets.digest(route.token))
      return nil unless token&.usable?
      return nil unless token.membership.active?
      return nil unless token.membership.discussion_group_id == route.group.id
      return nil unless token.membership.user.email.to_s.casecmp?(parsed.from_email.to_s)

      token
    end

    def process_unknown_route(parsed, route)
      record_business_status!("rejected", reason: route.reason)
      if route.group
        archive_rejection(parsed, group: route.group, reason: route.reason, metadata: route_metadata(route))
      end
      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "inbound recipient route rejected",
        metadata: route_metadata(route).merge(webhook_event_id: webhook_event.id, from_email: parsed.from_email)
      )
    end

    def membership_for_sender(parsed, group)
      user = User.find_by(email: parsed.from_email)
      return nil unless user

      group.memberships.active.find_by(user:)
    end

    def record_route!(route)
      webhook_event.merge_metadata!("inbound_route" => route_metadata(route))
    end

    def record_business_status!(status, reason:)
      webhook_event.merge_metadata!("business_status" => status, "business_reason" => reason)
    end

    def route_metadata(route)
      {
        kind: route.kind.to_s,
        command: route.command&.to_s,
        token_present: route.token.present?,
        group_id: route.group&.id,
        group_ids: route.groups.map(&:id),
        matched_addresses: route.matched_addresses,
        unknown_addresses: route.unknown_addresses,
        affected_recipients: route.affected_recipients,
        reason: route.reason
      }.compact
    end

    def link_message!(message)
      return unless message

      webhook_event.merge_related_records!(
        "discussion_group_id" => message.discussion_group_id,
        "email_message_id" => message.id,
        "message_thread_id" => message.message_thread_id
      )
    end

    def archive_message(parsed, group:, authorization:)
      message = ActiveRecord::Base.transaction do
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
      link_message!(message)
      message
    rescue ActiveRecord::RecordNotUnique
      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "duplicate inbound message ignored",
        metadata: { postmark_inbound_id: parsed.postmark_inbound_id, message_id: parsed.message_id }
      )
      message = EmailMessage.find_by(postmark_inbound_id: parsed.postmark_inbound_id) || EmailMessage.find_by(message_id: parsed.message_id)
      link_message!(message)
      message
    end

    def archive_rejection(parsed, group:, reason:, authorization: nil, metadata: {})
      message = group.email_messages.find_or_create_by!(postmark_inbound_id: parsed.postmark_inbound_id.presence || "rejected-#{SecureRandom.uuid}") do |message|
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
        }.merge(metadata.stringify_keys).compact
      end
      link_message!(message)

      OperationLog.record!(
        component: "inbound_email",
        severity: :warning,
        message: "inbound message rejected",
        metadata: { group_id: group.id, reason:, from_email: parsed.from_email }
      )
      message
    end

    def create_moderation_record(message, authorization)
      record = ModerationRecord.find_or_create_by!(discussion_group: message.discussion_group, email_message: message) do |record|
        record.membership = authorization.membership
        record.status = :pending
        record.reason = authorization.reason
      end
      webhook_event.merge_related_records!("moderation_record_id" => record.id)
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
