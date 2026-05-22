class AuthMailer < ApplicationMailer
  def login_challenge(challenge, secret)
    @challenge = challenge
    @secret = secret
    @magic_link = magic_login_url(secret) if challenge.magic_link?

    mail(to: challenge.email, subject: "Your Rubylist login #{challenge.magic_link? ? "link" : "code"}")
  end
end
