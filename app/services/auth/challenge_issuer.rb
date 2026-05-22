module Auth
  class ChallengeIssuer
    EXPIRATION = 15.minutes

    def initialize(email:, method:, ip:, user_agent:)
      @email = email.to_s.strip.downcase
      @login_method = method.to_s
      @ip = ip
      @user_agent = user_agent
    end

    def call
      user = User.find_or_create_by!(email:) do |new_user|
        new_user.status = :active
        new_user.role = :member
      end

      raw_secret = login_method == "magic_link" ? Secrets.token : Secrets.code
      challenge = user.auth_challenges.create!(
        email:,
        login_method:,
        token_digest: login_method == "magic_link" ? Secrets.digest(raw_secret) : nil,
        code_digest: login_method == "verification_code" ? Secrets.digest(raw_secret) : nil,
        expires_at: EXPIRATION.from_now,
        requested_ip: ip,
        requested_user_agent: user_agent
      )

      AuditLog.record!(
        action: "auth.challenge_issued",
        actor: user,
        auditable: challenge,
        ip:,
        user_agent:,
        metadata: { login_method: }
      )
      job_id = NotificationJob.perform_async("auth_challenge", challenge.id, raw_secret)
      Rails.logger.info do
        "auth.challenge_notification_enqueued challenge_id=#{challenge.id} login_method=#{login_method} job_id=#{job_id}"
      end
      challenge
    end

    private

    attr_reader :email, :login_method, :ip, :user_agent
  end
end
