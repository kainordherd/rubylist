module Email
  class ThreadResolver
    SUBJECT_PREFIX = /\A\s*((re|fw|fwd):\s*)+/i

    def initialize(parsed_message, group:)
      @parsed_message = parsed_message
      @group = group
    end

    def call
      referenced_message&.message_thread || find_or_create_thread
    end

    def normalized_subject
      parsed_message.subject.to_s.gsub(SUBJECT_PREFIX, "").strip.presence || "(no subject)"
    end

    private

    attr_reader :parsed_message, :group

    def referenced_message
      ids = [ parsed_message.in_reply_to, *parsed_message.references ].compact_blank
      return nil if ids.empty?

      group.email_messages.where(message_id: ids).order(received_at: :desc).first
    end

    def find_or_create_thread
      group.message_threads.find_or_create_by!(normalized_subject:) do |thread|
        thread.subject = normalized_subject
        thread.root_message_id = parsed_message.message_id
        thread.last_message_at = parsed_message.received_at
      end
    end
  end
end
