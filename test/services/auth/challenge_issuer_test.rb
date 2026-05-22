require "test_helper"

class Auth::ChallengeIssuerTest < ActiveSupport::TestCase
  test "creates magic link challenge and enqueues notification" do
    assert_difference -> { AuthChallenge.count }, 1 do
      assert_difference -> { NotificationJob.jobs.size }, 1 do
        @challenge = Auth::ChallengeIssuer.new(
          email: "Login-Recipient@example.com",
          method: "magic_link",
          ip: "127.0.0.1",
          user_agent: "test"
        ).call
      end
    end

    job = NotificationJob.jobs.last
    secret = job["args"][2]

    assert_equal "auth_challenge", job["args"][0]
    assert_equal @challenge.id, job["args"][1]
    assert_equal "login-recipient@example.com", @challenge.email
    assert_predicate @challenge, :magic_link?
    assert_equal Auth::Secrets.digest(secret), @challenge.token_digest
    assert_nil @challenge.code_digest
  end

  test "creates verification code challenge and enqueues notification" do
    assert_difference -> { AuthChallenge.count }, 1 do
      assert_difference -> { NotificationJob.jobs.size }, 1 do
        @challenge = Auth::ChallengeIssuer.new(
          email: "code-recipient@example.com",
          method: "verification_code",
          ip: "127.0.0.1",
          user_agent: "test"
        ).call
      end
    end

    job = NotificationJob.jobs.last
    secret = job["args"][2]

    assert_equal "auth_challenge", job["args"][0]
    assert_equal @challenge.id, job["args"][1]
    assert_predicate @challenge, :verification_code?
    assert_equal Auth::Secrets.digest(secret), @challenge.code_digest
    assert_nil @challenge.token_digest
  end
end
