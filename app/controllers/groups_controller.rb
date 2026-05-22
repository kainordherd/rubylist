class GroupsController < ApplicationController
  before_action :require_login
  before_action :set_group, only: :show
  before_action :authorize_group!, only: :show

  def index
    @groups = if admin?
      DiscussionGroup.order(:name)
    else
      DiscussionGroup.visibility_listed.or(DiscussionGroup.where(id: current_user.memberships.select(:discussion_group_id))).order(:name)
    end
  end

  def show
    @membership = @group.memberships.find_by(user: current_user)
    @threads = @group.message_threads.order(last_message_at: :desc).includes(:email_messages)
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to view that group."
  end
end
