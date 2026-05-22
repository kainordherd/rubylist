require "test_helper"

class NotificationJobTest < ActiveSupport::TestCase
  test "delivers auth challenge login email" do
    user = create_user(email: "auth-job@example.com")
    challenge = user.auth_challenges.create!(
      email: user.email,
      login_method: :magic_link,
      token_digest: Auth::Secrets.digest("secret"),
      expires_at: 15.minutes.from_now,
      requested_ip: "127.0.0.1",
      requested_user_agent: "test"
    )

    assert_difference -> { ActionMailer::Base.deliveries.size }, 1 do
      NotificationJob.new.perform("auth_challenge", challenge.id, "secret")
    end

    mail = ActionMailer::Base.deliveries.last
    assert_equal [ user.email ], mail.to
    assert_equal "Your Rubylist login link", mail.subject
    assert_includes mail.body.encoded, Rails.application.routes.url_helpers.magic_login_path("secret")
  end

  test "does not deliver expired auth challenge login email" do
    user = create_user(email: "expired-auth-job@example.com")
    challenge = user.auth_challenges.create!(
      email: user.email,
      login_method: :verification_code,
      code_digest: Auth::Secrets.digest("123456"),
      expires_at: 1.minute.ago,
      requested_ip: "127.0.0.1",
      requested_user_agent: "test"
    )

    assert_no_difference -> { ActionMailer::Base.deliveries.size } do
      NotificationJob.new.perform("auth_challenge", challenge.id, "123456")
    end
  end
end
