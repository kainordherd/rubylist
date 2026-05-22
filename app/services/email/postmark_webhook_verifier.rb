require "ipaddr"

module Email
  class PostmarkWebhookVerifier
    class VerificationError < StandardError; end

    ALLOWED_SOURCE_IPS = %w[
      3.134.147.250
      50.31.156.6
      50.31.156.77
      18.217.206.57
    ].map { |ip| IPAddr.new(ip) }.freeze
    ENABLED_VALUES = %w[1 true yes on].freeze

    def initialize(request)
      @request = request
    end

    def verify!
      return true unless ip_verification_enabled?
      return true if allowed_source_ip?

      raise VerificationError, "Postmark webhook source IP is not allowed"
    end

    private

    attr_reader :request

    def ip_verification_enabled?
      ENABLED_VALUES.include?(ENV["POSTMARK_WEBHOOK_VERIFY_IP"].to_s.strip.downcase)
    end

    def allowed_source_ip?
      source_ip = source_ip_from_request
      return false if source_ip.blank?

      parsed_ip = IPAddr.new(source_ip)
      ALLOWED_SOURCE_IPS.any? { |allowed_ip| allowed_ip == parsed_ip }
    rescue IPAddr::InvalidAddressError
      false
    end

    def source_ip_from_request
      header_name = ENV["POSTMARK_WEBHOOK_IP_HEADER"].presence
      raw_source = header_name ? request.headers[header_name].to_s : request.remote_ip.to_s
      raw_source.split(",").first.to_s.strip
    end
  end
end
