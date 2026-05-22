module Admin
  class MembershipsController < ApplicationController
    before_action :set_group
    before_action :set_membership, only: %i[update destroy suspend reactivate]

    def create
      user = User.find_or_create_by!(email: params[:email].to_s.strip.downcase)
      membership = @group.memberships.find_or_initialize_by(user:)
      should_send_invitation = membership.new_record? || membership.invited? || membership.left? || membership.removed?
      membership.assign_attributes(
        role: params[:role].presence || membership.role || :participant,
        status: should_send_invitation ? :invited : membership.status,
        invited_at: Time.current,
        invited_by: current_user,
        changed_by: current_user,
        delivery_enabled: true
      )
      membership.save!
      NotificationJob.perform_async("membership_invitation", membership.id) if membership.invited?
      audit!("membership.invite", auditable: membership, metadata: { discussion_group_id: @group.id })
      redirect_to admin_group_path(@group), notice: "Invitation recorded."
    end

    def update
      @membership.update!(
        role: params[:role],
        delivery_enabled: params[:delivery_enabled] == "1",
        moderation_required: params[:moderation_required] == "1",
        changed_by: current_user
      )
      audit!("membership.update", auditable: @membership, metadata: { discussion_group_id: @group.id })
      redirect_to admin_group_path(@group), notice: "Membership updated."
    end

    def suspend
      @membership.update!(status: :suspended, delivery_enabled: false, suspended_at: Time.current, changed_by: current_user)
      audit!("membership.suspend", auditable: @membership, metadata: { discussion_group_id: @group.id })
      redirect_to admin_group_path(@group), notice: "Member suspended."
    end

    def reactivate
      @membership.update!(
        status: :active,
        delivery_enabled: true,
        joined_at: @membership.joined_at || Time.current,
        left_at: nil,
        suspended_at: nil,
        removed_at: nil,
        changed_by: current_user
      )
      audit!("membership.reactivate", auditable: @membership, metadata: { discussion_group_id: @group.id })
      redirect_to admin_group_path(@group), notice: "Member reactivated."
    end

    def destroy
      @membership.update!(status: :removed, delivery_enabled: false, removed_at: Time.current, changed_by: current_user)
      audit!("membership.remove", auditable: @membership, metadata: { discussion_group_id: @group.id })
      redirect_to admin_group_path(@group), notice: "Member removed."
    end

    private

    def set_group
      @group = DiscussionGroup.find_by!(slug: params[:group_id])
    end

    def set_membership
      @membership = @group.memberships.find(params[:id])
    end
  end
end
