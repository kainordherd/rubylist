require "test_helper"

class Auth::ChallengeVerifierTest < ActiveSupport::TestCase
  test "magic token can only be consumed once" do
    user = create_user(email: "login@example.com")
    token = Auth::Secrets.token
    challenge = user.auth_challenges.create!(
      email: user.email,
      login_method: :magic_link,
      token_digest: Auth::Secrets.digest(token),
      expires_at: 15.minutes.from_now,
      requested_ip: "127.0.0.1"
    )

    verified = Auth::ChallengeVerifier.verify_magic_token!(token:, ip: "127.0.0.1", user_agent: "test")

    assert_equal user, verified
    assert challenge.reload.consumed?
    assert_raises(Auth::ChallengeVerifier::VerificationError) do
      Auth::ChallengeVerifier.verify_magic_token!(token:, ip: "127.0.0.1", user_agent: "test")
    end
    failure = AuditLog.where(action: "auth.challenge_failed").sole
    assert_equal challenge, failure.auditable
    assert_equal "already_consumed", failure.metadata["reason"]
  end

  test "verification code rejects expired challenges" do
    user = create_user(email: "code@example.com")
    code = "123456"
    user.auth_challenges.create!(
      email: user.email,
      login_method: :verification_code,
      code_digest: Auth::Secrets.digest(code),
      expires_at: 1.minute.ago,
      requested_ip: "127.0.0.1"
    )

    assert_raises(Auth::ChallengeVerifier::VerificationError) do
      Auth::ChallengeVerifier.verify_code!(email: user.email, code:, ip: "127.0.0.1", user_agent: "test")
    end
    failure = AuditLog.where(action: "auth.challenge_failed").sole
    assert_equal "expired", failure.metadata["reason"]
    assert_equal "verification_code", failure.metadata["login_method"]
  end

  test "unknown magic token is audited without storing the token" do
    assert_raises(Auth::ChallengeVerifier::VerificationError) do
      Auth::ChallengeVerifier.verify_magic_token!(token: "not-real", ip: "127.0.0.1", user_agent: "test")
    end

    failure = AuditLog.where(action: "auth.challenge_failed").sole
    assert_equal "not_found", failure.metadata["reason"]
    assert_equal "magic_link", failure.metadata["login_method"]
    refute_includes failure.metadata.values.join(" "), "not-real"
  end
end
