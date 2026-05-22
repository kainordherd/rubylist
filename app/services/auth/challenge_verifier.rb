module Auth
  class ChallengeVerifier
    VerificationError = Class.new(StandardError)

    def self.verify_magic_token!(token:, ip:, user_agent:)
      digest = Secrets.digest(token)
      challenge = AuthChallenge.magic_link.find_by(token_digest: digest)
      unless challenge
        audit_failure!(login_method: "magic_link", reason: "not_found", ip:, user_agent:)
        raise VerificationError, "invalid or expired login challenge"
      end

      verify!(challenge:, secret: token, digest_column: :token_digest, ip:, user_agent:)
    end

    def self.verify_code!(email:, code:, ip:, user_agent:)
      normalized_email = email.to_s.strip.downcase
      challenges = AuthChallenge.verification_code.where(email: normalized_email).order(created_at: :desc).limit(5)
      challenge = challenges.detect { |candidate| Secrets.secure_compare(code, candidate.code_digest) }
      unless challenge
        audit_failure!(email: normalized_email, login_method: "verification_code", reason: "not_found", ip:, user_agent:)
        raise VerificationError, "invalid or expired verification code"
      end

      verify!(challenge:, secret: code, digest_column: :code_digest, ip:, user_agent:)
    end

    def self.verify!(challenge:, secret:, digest_column:, ip:, user_agent:)
      unless challenge.usable?
        audit_failure!(challenge:, reason: challenge.expired? ? "expired" : "already_consumed", ip:, user_agent:)
        raise VerificationError, "invalid or expired login challenge"
      end

      unless Secrets.secure_compare(secret, challenge.public_send(digest_column))
        audit_failure!(challenge:, reason: "secret_mismatch", ip:, user_agent:)
        raise VerificationError, "invalid or expired login challenge"
      end

      challenge.consume!(ip:, user_agent:)
      user = challenge.user || User.find_or_create_by!(email: challenge.email)
      user.update!(last_login_at: Time.current, last_login_ip: ip)
      AuditLog.record!(
        action: "auth.challenge_consumed",
        actor: user,
        auditable: challenge,
        ip:,
        user_agent:,
        metadata: { login_method: challenge.login_method }
      )
      user
    rescue ActiveRecord::RecordInvalid
      audit_failure!(challenge:, reason: "consume_failed", ip:, user_agent:)
      raise VerificationError, "invalid or expired login challenge"
    end

    def self.audit_failure!(challenge: nil, email: nil, login_method: nil, reason:, ip:, user_agent:)
      AuditLog.record!(
        action: "auth.challenge_failed",
        actor: challenge&.user,
        auditable: challenge,
        ip:,
        user_agent:,
        metadata: {
          email: email || challenge&.email,
          login_method: login_method || challenge&.login_method,
          reason:
        }.compact
      )
    end
  end
end
