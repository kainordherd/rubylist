class MembershipsController < ApplicationController
  before_action :require_login
  before_action :set_group

  def create
    return redirect_to(group_path(@group), alert: "You are not authorized to join this group.") unless @group.joinable_by?(current_user)

    membership = @group.memberships.find_or_initialize_by(user: current_user)
    membership.status = :active
    membership.delivery_enabled = true
    membership.joined_at ||= Time.current
    membership.left_at = nil
    membership.suspended_at = nil
    membership.removed_at = nil
    membership.changed_by = current_user
    membership.save!
    audit!("membership.join", auditable: membership, metadata: { discussion_group_id: @group.id })
    redirect_to group_path(@group), notice: "Joined #{@group.name}."
  end

  def destroy
    membership = @group.memberships.find_by!(user: current_user)
    membership.update!(status: :left, delivery_enabled: false, left_at: Time.current, changed_by: current_user)
    audit!("membership.leave", auditable: membership, metadata: { discussion_group_id: @group.id })
    redirect_to groups_path, notice: "Left #{@group.name}."
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end
end
