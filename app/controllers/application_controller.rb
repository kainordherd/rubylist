class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :current_user, :logged_in?, :admin?

  private

  def current_user
    @current_user ||= User.active.find_by(id: session[:user_id]) if session[:user_id]
  end

  def logged_in?
    current_user.present?
  end

  def admin?
    current_user&.admin?
  end

  def require_login
    return if logged_in?

    redirect_to login_path, alert: "Please sign in first."
  end

  def require_admin
    require_login
    return if performed?
    return if admin?

    redirect_to root_path, alert: "Admins only."
  end

  def audit!(action, auditable: nil, metadata: {})
    AuditLog.record!(
      action:,
      actor: current_user,
      auditable:,
      ip: request.remote_ip,
      user_agent: request.user_agent,
      metadata:
    )
  end
end
