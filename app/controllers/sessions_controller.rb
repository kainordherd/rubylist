class SessionsController < ApplicationController
  before_action :require_login, only: :destroy

  def new
  end

  def create
    login_method = params[:login_method] == "verification_code" ? "verification_code" : "magic_link"
    Auth::ChallengeIssuer.new(
      email: params[:email],
      method: login_method,
      ip: request.remote_ip,
      user_agent: request.user_agent
    ).call
    redirect_to login_path(email: params[:email]), notice: "Check your email for the login #{login_method == "magic_link" ? "link" : "code"}."
  rescue ActiveRecord::RecordInvalid
    flash.now[:alert] = "Enter a valid email address."
    render :new, status: :unprocessable_entity
  end

  def magic
    user = Auth::ChallengeVerifier.verify_magic_token!(
      token: params[:token],
      ip: request.remote_ip,
      user_agent: request.user_agent
    )
    session[:user_id] = user.id
    redirect_to root_path, notice: "Signed in."
  rescue Auth::ChallengeVerifier::VerificationError
    redirect_to login_path, alert: "That login link is invalid or expired."
  end

  def verify_code
    user = Auth::ChallengeVerifier.verify_code!(
      email: params[:email],
      code: params[:code],
      ip: request.remote_ip,
      user_agent: request.user_agent
    )
    session[:user_id] = user.id
    redirect_to root_path, notice: "Signed in."
  rescue Auth::ChallengeVerifier::VerificationError
    redirect_to login_path(email: params[:email]), alert: "That verification code is invalid or expired."
  end

  def destroy
    audit!("auth.logout")
    reset_session
    redirect_to login_path, notice: "Signed out."
  end
end
