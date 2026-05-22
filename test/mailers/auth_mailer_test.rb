require "test_helper"

class AuthMailerTest < ActionMailer::TestCase
  test "login challenge uses login sender and plain text stream" do
    user = create_user(email: "login-recipient@example.com")
    challenge = user.auth_challenges.create!(
      email: user.email,
      login_method: :magic_link,
      token_digest: Auth::Secrets.digest("secret"),
      expires_at: 15.minutes.from_now,
      requested_ip: "127.0.0.1",
      requested_user_agent: "test"
    )

    mail = AuthMailer.login_challenge(challenge, "secret").message

    assert_equal [ Mail::Address.new(Rails.application.config.x.login_mail_from).address ], mail.from
    assert_equal "text/plain", mail.mime_type
    assert_equal Rails.application.config.x.postmark_system_message_stream, mail["X-PM-Message-Stream"].value
  end
end
