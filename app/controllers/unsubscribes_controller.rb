class UnsubscribesController < ApplicationController
  skip_forgery_protection only: :create

  def show
    @raw_token = params[:token]
    @token = find_token
    return render :invalid, status: :not_found unless @token&.usable?

    @membership = @token.membership
    @group = @membership.discussion_group
  end

  def create
    token = find_token
    return head :not_found unless token&.usable?

    ActiveRecord::Base.transaction do
      token.use!(ip: request.remote_ip, user_agent: request.user_agent)
      token.membership.update!(status: :left, delivery_enabled: false, left_at: Time.current)
      AuditLog.record!(
        action: "membership.unsubscribe",
        actor: token.membership.user,
        auditable: token.membership,
        ip: request.remote_ip,
        user_agent: request.user_agent,
        metadata: { discussion_group_id: token.membership.discussion_group_id }
      )
    end
    respond_to do |format|
      format.html { redirect_to groups_path, notice: "You have left #{token.membership.discussion_group.name}." }
      format.text { render plain: "unsubscribed\n" }
    end
  end

  private

  def find_token
    UnsubscribeToken.find_by(token_digest: Auth::Secrets.digest(params[:token]))
  end
end
