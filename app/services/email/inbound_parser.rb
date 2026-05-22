module Email
  ParsedMessage = Data.define(
    :postmark_inbound_id,
    :message_id,
    :subject,
    :from_email,
    :from_name,
    :reply_to_email,
    :to_addresses,
    :cc_addresses,
    :references,
    :in_reply_to,
    :body_text,
    :raw_headers,
    :received_at,
    :attachments,
    :auto_submitted
  )

  class InboundParser
    def initialize(payload)
      @payload = payload.to_h
    end

    def call
      ParsedMessage.new(
        postmark_inbound_id: payload["ID"].presence,
        message_id: header("Message-ID").presence || payload["MessageID"].presence || payload["MessageId"].presence,
        subject: payload["Subject"].presence || "(no subject)",
        from_email: address_from_full(payload["FromFull"]) || address_from_string(payload["From"]),
        from_name: payload.dig("FromFull", "Name").presence || payload["FromName"].presence,
        reply_to_email: address_from_string(payload["ReplyTo"]) || header_address("Reply-To"),
        to_addresses: addresses_from_full(payload["ToFull"]).presence || addresses_from_string(payload["To"]),
        cc_addresses: addresses_from_full(payload["CcFull"]).presence || addresses_from_string(payload["Cc"]),
        references: header_values("References"),
        in_reply_to: header("In-Reply-To").presence,
        body_text: payload["TextBody"].to_s,
        raw_headers: headers_hash,
        received_at: parsed_date || Time.current,
        attachments: Array(payload["Attachments"]),
        auto_submitted: auto_submitted?
      )
    end

    private

    attr_reader :payload

    def headers
      @headers ||= Array(payload["Headers"])
    end

    def headers_hash
      headers.each_with_object({}) do |header, result|
        name = header["Name"].to_s
        result[name] ||= []
        result[name] << header["Value"].to_s
      end
    end

    def header(name)
      headers.find { |header| header["Name"].to_s.casecmp?(name) }&.fetch("Value", nil).to_s
    end

    def header_values(name)
      header(name).to_s.scan(/<[^>]+>|[^\s]+/)
    end

    def header_address(name)
      address_from_string(header(name))
    end

    def address_from_full(value)
      return nil unless value.is_a?(Hash)

      value["Email"].to_s.downcase.presence
    end

    def addresses_from_full(values)
      Array(values).filter_map { |entry| address_from_full(entry) }
    end

    def address_from_string(value)
      addresses_from_string(value).first
    end

    def addresses_from_string(value)
      return [] if value.blank?

      Mail::AddressList.new(value).addresses.map { |address| address.address.to_s.downcase }.uniq
    rescue Mail::Field::ParseError, Mail::Field::IncompleteParseError
      value.to_s.split(",").filter_map { |part| part[/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i]&.downcase }.uniq
    end

    def parsed_date
      Time.zone.parse(payload["Date"].to_s)
    rescue ArgumentError, TypeError
      nil
    end

    def auto_submitted?
      auto = header("Auto-Submitted")
      precedence = header("Precedence")
      suppress = header("X-Auto-Response-Suppress")
      auto.present? && auto != "no" || precedence.match?(/bulk|junk|list/i) || suppress.present?
    end
  end
end
