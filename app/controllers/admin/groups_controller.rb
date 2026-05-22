module Admin
  class GroupsController < ApplicationController
    before_action :set_group, only: %i[show edit update destroy]

    def index
      @groups = DiscussionGroup.order(:name)
    end

    def show
      @memberships = @group.memberships.includes(:user).order(:role, :status, "users.email")
      @pending_moderation = @group.moderation_records.pending.includes(:email_message).order(created_at: :asc)
    end

    def new
      @group = DiscussionGroup.new(defaults)
    end

    def create
      @group = DiscussionGroup.new(group_params)
      @group.created_by = current_user
      owner_membership = nil

      ActiveRecord::Base.transaction do
        @group.save!
        owner_membership = @group.ensure_owner_membership!(current_user)
        audit!("discussion_group.create", auditable: @group)
        audit!("membership.owner_created", auditable: owner_membership, metadata: { discussion_group_id: @group.id })
      end

      redirect_to admin_group_path(@group), notice: "Group created."
    rescue ActiveRecord::RecordInvalid => e
      @group ||= DiscussionGroup.new(group_params)
      @group.errors.add(:base, e.record.errors.full_messages.to_sentence) unless e.record == @group
      render :new, status: :unprocessable_entity
    end

    def edit
    end

    def update
      if @group.update(group_params)
        audit!("discussion_group.update", auditable: @group)
        redirect_to admin_group_path(@group), notice: "Group updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @group.update!(status: :archived)
      audit!("discussion_group.archive", auditable: @group)
      redirect_to admin_groups_path, notice: "Group archived."
    end

    private

    def set_group
      @group = DiscussionGroup.find_by!(slug: params[:id])
    end

    def defaults
      {
        posting_policy: :members_only,
        moderation_policy: :no_moderation,
        archive_visibility: :members_only_archive,
        allowed_attachment_types: Email::AttachmentStore::DEFAULT_ALLOWED_TYPES
      }
    end

    def group_params
      raw_types = params.dig(:discussion_group, :allowed_attachment_types)
      permitted = params.require(:discussion_group).permit(
        :name,
        :slug,
        :posting_address,
        :description,
        :status,
        :visibility,
        :posting_policy,
        :moderation_policy,
        :archive_visibility,
        :subject_prefix,
        :subject_prefix_enabled,
        :max_attachment_bytes
      )
      permitted[:allowed_attachment_types] = raw_types.to_s.split(/[,\n]/).map(&:strip).compact_blank
      permitted
    end
  end
end
