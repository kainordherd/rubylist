module Email
  class LoopGuard
    DUPLICATE_CONTENT_WINDOW = 10.minutes

    Rejection = Data.define(:reason)

    def initialize(parsed_message, group:)
      @parsed_message = parsed_message
      @group = group
    end

    def rejection
      return Rejection.new("auto-submitted message") if parsed_message.auto_submitted
      return Rejection.new("missing sender") if parsed_message.from_email.blank?
      return Rejection.new("missing plain text body") if parsed_message.body_text.blank?
      return Rejection.new("message id already archived") if duplicate_message_id?
      return Rejection.new("duplicate recent message content") if duplicate_recent_content?
      return Rejection.new("message appears to have been emitted by this list") if list_id_seen?
      return Rejection.new("message appears to be a reflected list delivery") if rubylist_delivery_header_seen?
      return Rejection.new("sender authentication failed") if authentication_failed?

      nil
    end

    private

    attr_reader :parsed_message, :group

    def duplicate_message_id?
      parsed_message.message_id.present? && EmailMessage.exists?(message_id: parsed_message.message_id)
    end

    def duplicate_recent_content?
      return false if parsed_message.message_id.present?

      group.email_messages
        .where(from_email: parsed_message.from_email)
        .where(subject: parsed_message.subject)
        .where(body_digest: Digest::SHA256.hexdigest(parsed_message.body_text))
        .where(received_at: DUPLICATE_CONTENT_WINDOW.ago..)
        .where.not(status: EmailMessage.statuses[:rejected])
        .exists?
    end

    def list_id_seen?
      raw_header_values("List-Id").any? { |value| value.include?(group.list_id) }
    end

    def rubylist_delivery_header_seen?
      raw_header_values("X-Rubylist-Delivery-ID").any?
    end

    def authentication_failed?
      results = raw_header_values("Authentication-Results").join(" ")
      return false if results.blank?
      return true if results.match?(/dmarc=fail/i)

      results.match?(/spf=fail/i) && results.match?(/dkim=fail/i)
    end

    def raw_header_values(name)
      key, values = parsed_message.raw_headers.find { |header_name, _| header_name.to_s.casecmp?(name) }
      key ? Array(values) : []
    end
  end
end
