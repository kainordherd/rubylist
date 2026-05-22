module Email
  class PostmarkWebhookVerifier
    class VerificationError < StandardError; end

    def initialize(request)
      @request = request
    end

    def verify!
      return true if bearer_token_valid?
      return true if basic_auth_valid?

      raise VerificationError, "invalid Postmark webhook credentials"
    end

    private

    attr_reader :request

    def bearer_token_valid?
      expected = ENV["POSTMARK_WEBHOOK_TOKEN"].presence
      return false unless expected

      provided = request.authorization.to_s.delete_prefix("Bearer ").presence
      secure_compare(provided, expected)
    end

    def basic_auth_valid?
      expected_user = ENV["POSTMARK_WEBHOOK_USERNAME"].presence
      expected_password = ENV["POSTMARK_WEBHOOK_PASSWORD"].presence
      return false unless expected_user && expected_password

      ActionController::HttpAuthentication::Basic.authenticate(request) do |user, password|
        secure_compare(user, expected_user) && secure_compare(password, expected_password)
      end
    end

    def secure_compare(value, expected)
      value.present? &&
        ActiveSupport::SecurityUtils.secure_compare(value.to_s, expected.to_s)
    rescue ArgumentError
      false
    end
  end
end
