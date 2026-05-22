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
    @archive_counts = EmailMessage.in_archive.where(discussion_group: @groups).group(:discussion_group_id).count
  end

  def show
    @membership = @group.memberships.find_by(user: current_user)
    @recent_messages = archive_messages.recent_first.limit(100).includes(:message_thread)
    @archive_month_counts = archive_month_counts
    @archive_years = @archive_month_counts.keys.map(&:first).uniq.sort.reverse
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to view that group."
  end

  def archive_messages
    @archive_messages ||= @group.email_messages.in_archive
  end

  def archive_month_counts
    archive_messages
      .reorder(nil)
      .group(
        Arel.sql("EXTRACT(YEAR FROM received_at)::integer"),
        Arel.sql("EXTRACT(MONTH FROM received_at)::integer")
      )
      .count
  end
end
