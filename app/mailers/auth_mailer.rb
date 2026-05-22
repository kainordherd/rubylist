class AuthMailer < ApplicationMailer
  def login_challenge(challenge, secret)
    @challenge = challenge
    @secret = secret
    @magic_link = magic_login_url(secret) if challenge.magic_link?

    headers["X-PM-Message-Stream"] = Rails.application.config.x.postmark_system_message_stream
    mail(
      to: challenge.email,
      from: Rails.application.config.x.login_mail_from,
      subject: "Your Rubylist login #{challenge.magic_link? ? "link" : "code"}"
    )
  end
end
