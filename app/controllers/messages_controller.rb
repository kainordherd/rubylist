class MessagesController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!

  def show
    @message = @group.email_messages.find(params[:id])
    @thread_messages = @message.message_thread&.email_messages&.order(:received_at) || @group.email_messages.where(id: @message.id)
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to view that archive."
  end
end
