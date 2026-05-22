class MessagesController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!

  def show
    @message = @group.email_messages.in_archive.find(params[:id])
    @thread = @message.message_thread
    @thread_messages = thread_messages
    current_index = @thread_messages.index { |message| message.id == @message.id }
    @previous_message = @thread_messages[current_index - 1] if current_index&.positive?
    @next_message = @thread_messages[current_index + 1] if current_index
    @month_date = @message.received_at.to_date.beginning_of_month
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to view that archive."
  end

  def thread_messages
    if @thread
      @thread.email_messages.in_archive.order(:received_at, :id).to_a
    else
      [ @message ]
    end
  end
end
