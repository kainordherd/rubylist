module Email
  class WebPost
    Result = Data.define(:success, :message, :moderation_record, :notice, :error)

    def initialize(group:, user:, subject:, body_text:, parent_message: nil, ip: nil, user_agent: nil)
      @group = group
      @user = user
      @subject = subject.to_s.gsub(/[\r\n]+/, " ").strip
      @body_text = body_text.to_s.gsub(/\r\n?/, "\n")
      @parent_message = parent_message
      @ip = ip
      @user_agent = user_agent
    end

    def call
      error = validation_error
      return failure(error) if error

      parsed = parsed_message
      rejection = LoopGuard.new(parsed, group:).rejection
      return failure(rejection.reason) if rejection

      authorization = SenderAuthorizer.new(parsed, group:).call
      return failure(authorization.reason) unless authorization.allowed

      create_message!(parsed, authorization)
    end

    private

    attr_reader :group, :user, :subject, :body_text, :parent_message, :ip, :user_agent

    def validation_error
      return "Subject can't be blank." if subject.blank?
      return "Subject is too long." if subject.length > 255
      return "Message body can't be blank." if body_text.strip.blank?
      return "Reply target is not in this group." if parent_message && parent_message.discussion_group_id != group.id
      return "Duplicate recent post." if duplicate_recent_post?

      nil
    end

    def duplicate_recent_post?
      group.email_messages
        .where(from_email: user.email)
        .where(subject:)
        .where(body_digest: ::Digest::SHA256.hexdigest(body_text))
        .where(received_at: LoopGuard::DUPLICATE_CONTENT_WINDOW.ago..)
        .where.not(status: EmailMessage.statuses[:rejected])
        .exists?
    end

    def parsed_message
      received_at = Time.current
      message_id = "<rubylist-web-#{SecureRandom.uuid}@#{Rails.application.config.x.mail_domain}>"
      references = parent_references

      Email::ParsedMessage.new(
        postmark_inbound_id: nil,
        message_id:,
        subject:,
        from_email: user.email,
        from_name: user.name_for_display,
        reply_to_email: nil,
        to_addresses: [ group.posting_address ],
        cc_addresses: [],
        references:,
        in_reply_to: parent_message&.reply_message_id,
        body_text:,
        raw_headers: raw_headers(message_id, references),
        received_at:,
        attachments: [],
        auto_submitted: false
      )
    end

    def parent_references
      return [] unless parent_message

      [ *parent_message.references_header, parent_message.reply_message_id ].compact_blank.uniq
    end

    def raw_headers(message_id, references)
      headers = {
        "Message-ID" => [ message_id ],
        "From" => [ user.email ],
        "To" => [ group.posting_address ],
        "X-Rubylist-Web-Post" => [ "true" ]
      }
      headers["In-Reply-To"] = [ parent_message.reply_message_id ] if parent_message
      headers["References"] = [ references.join(" ") ] if references.any?
      headers
    end

    def create_message!(parsed, authorization)
      message = nil
      moderation_record = nil

      ActiveRecord::Base.transaction do
        thread = ThreadResolver.new(parsed, group:).call
        message = group.email_messages.create!(
          message_thread: thread,
          author: authorization.user,
          membership: authorization.membership,
          message_id: parsed.message_id,
          subject: parsed.subject,
          from_email: parsed.from_email,
          from_name: parsed.from_name,
          reply_to_email: parsed.reply_to_email,
          to_addresses: parsed.to_addresses,
          cc_addresses: parsed.cc_addresses,
          references_header: parsed.references,
          in_reply_to: parsed.in_reply_to,
          body_text: parsed.body_text,
          body_digest: ::Digest::SHA256.hexdigest(parsed.body_text),
          status: authorization.moderation_required ? :pending_moderation : :archived,
          moderation_status: authorization.moderation_required ? :moderation_pending : :moderation_not_required,
          received_at: parsed.received_at,
          archived_at: Time.current,
          raw_headers: parsed.raw_headers,
          metadata: { "source" => "web" }
        )
        thread.touch_from_message!(message)
        moderation_record = create_moderation_record(message, authorization) if authorization.moderation_required
        AuditLog.record!(
          action: "email.web_posted",
          actor: user,
          auditable: message,
          ip:,
          user_agent:,
          metadata: {
            discussion_group_id: group.id,
            parent_message_id: parent_message&.id,
            moderation_required: authorization.moderation_required
          }.compact
        )
      end

      Email::DistributeMessageJob.perform_async(message.id) unless moderation_record
      notice = moderation_record ? "Message queued for moderation." : "Message posted."
      Result.new(true, message, moderation_record, notice, nil)
    rescue ActiveRecord::RecordNotUnique
      failure("Duplicate message.")
    end

    def create_moderation_record(message, authorization)
      ModerationRecord.create!(
        discussion_group: group,
        email_message: message,
        membership: authorization.membership,
        status: :pending,
        reason: authorization.reason
      )
    end

    def failure(error)
      Result.new(false, nil, nil, nil, error)
    end
  end
end
