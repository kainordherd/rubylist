module Auth
  module Secrets
    module_function

    def token
      SecureRandom.urlsafe_base64(32)
    end

    def code
      SecureRandom.random_number(1_000_000).to_s.rjust(6, "0")
    end

    def digest(value)
      OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, value.to_s)
    end

    def secure_compare(value, digest)
      ActiveSupport::SecurityUtils.secure_compare(self.digest(value), digest.to_s)
    rescue ArgumentError
      false
    end
  end
end
