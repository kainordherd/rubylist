module Admin
  class ModerationController < ApplicationController
    def index
      @status = params[:status].presence || "pending"
      @records = ModerationRecord.includes(:moderator, :discussion_group, :email_message, membership: :user)
      @records = @records.where(status: ModerationRecord.statuses.fetch(@status)) if ModerationRecord.statuses.key?(@status)
      @records = @records.order(ordering).limit(200)
    end

    def update
      record = ModerationRecord.find(params[:id])
      status = params[:decision] == "approved" ? "approved" : "rejected"
      recorded = Moderation::Decision.new(record:, moderator: current_user, status:, reason: params[:reason]).call
      notice = recorded ? "Moderation decision recorded." : "Moderation record was already decided."
      redirect_to admin_moderation_index_path(status: params[:status].presence || "pending"), notice:
    end

    private

    def ordering
      @status == "pending" ? { created_at: :asc } : { decided_at: :desc, created_at: :desc }
    end
  end
end
