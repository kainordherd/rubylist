module Email
  class AttachmentStore
    DEFAULT_ALLOWED_TYPES = %w[
      text/plain
      text/csv
      application/pdf
      image/png
      image/jpeg
      image/gif
    ].freeze

    def initialize(message, attachments)
      @message = message
      @attachments = Array(attachments)
    end

    def call
      attachments.each { |attachment| store_one(attachment.to_h) }
    end

    private

    attr_reader :message, :attachments

    def store_one(attachment)
      filename = attachment["Name"].presence || "attachment"
      content_type = attachment["ContentType"].to_s.presence || "application/octet-stream"
      bytes = Base64.decode64(attachment["Content"].to_s)
      checksum = Digest::SHA256.hexdigest(bytes)
      storage_key = "#{message.id}/#{SecureRandom.uuid}-#{filename.parameterize.presence || "attachment"}"
      accepted = allowed?(content_type, bytes.bytesize)

      record = message.email_attachments.create!(
        filename:,
        content_type:,
        byte_size: bytes.bytesize,
        checksum:,
        storage_key:,
        status: accepted ? :accepted : :rejected,
        rejection_reason: accepted ? nil : rejection_reason(content_type, bytes.bytesize),
        metadata: { "postmark_content_id" => attachment["ContentID"] }
      )

      write_file(record.storage_path, bytes) if accepted
    end

    def allowed?(content_type, byte_size)
      byte_size <= message.discussion_group.max_attachment_bytes &&
        allowed_types.include?(content_type)
    end

    def allowed_types
      message.discussion_group.allowed_attachment_types.presence || DEFAULT_ALLOWED_TYPES
    end

    def rejection_reason(content_type, byte_size)
      return "too large" if byte_size > message.discussion_group.max_attachment_bytes

      "content type #{content_type} is not allowed"
    end

    def write_file(path, bytes)
      FileUtils.mkdir_p(path.dirname)
      File.binwrite(path, bytes)
    end
  end
end
