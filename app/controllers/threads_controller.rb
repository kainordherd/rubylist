class ThreadsController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!

  def show
    @thread = @group.message_threads.find(params[:id])
    @messages = @thread.email_messages.in_archive.order(:received_at, :id).to_a
    raise ActiveRecord::RecordNotFound if @messages.empty?

    @first_message = @messages.first
    @last_message = @messages.last
    @month_date = @first_message.received_at.to_date.beginning_of_month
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
