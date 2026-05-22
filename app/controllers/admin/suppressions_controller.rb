module Admin
  class SuppressionsController < ApplicationController
    def index
      @suppressions = Suppression.order(occurred_at: :desc, id: :desc).limit(200)
      @suppression = Suppression.new(reason: :manual)
    end

    def create
      email = params[:email].to_s.strip.downcase
      suppression = Suppression.find_or_initialize_by(email:, status: :active)
      suppression.assign_attributes(
        reason: :manual,
        source: "admin",
        occurred_at: Time.current,
        details: (suppression.details || {}).merge("note" => params[:note].to_s, "actor_id" => current_user.id).compact
      )
      suppression.save!
      mark_memberships_undeliverable!(email)
      audit!("suppression.create", auditable: suppression, metadata: { email: })
      OperationLog.record!(
        component: "suppressions",
        message: "manual suppression created",
        metadata: { suppression_id: suppression.id, email:, actor_id: current_user.id }
      )
      redirect_to admin_suppressions_path, notice: "Suppression recorded."
    rescue ActiveRecord::RecordInvalid => e
      @suppression = e.record
      @suppressions = Suppression.order(occurred_at: :desc, id: :desc).limit(200)
      render :index, status: :unprocessable_entity
    end

    def resolve
      suppression = Suppression.find(params[:id])
      suppression.update!(
        status: :resolved,
        details: (suppression.details || {}).merge(
          "resolved_at" => Time.current.iso8601,
          "resolved_by_id" => current_user.id,
          "resolution_note" => params[:note].to_s
        ).compact
      )
      audit!("suppression.resolve", auditable: suppression, metadata: { email: suppression.email })
      OperationLog.record!(
        component: "suppressions",
        message: "suppression resolved",
        metadata: { suppression_id: suppression.id, email: suppression.email, actor_id: current_user.id }
      )
      redirect_to admin_suppressions_path, notice: "Suppression resolved."
    end

    private

    def mark_memberships_undeliverable!(email)
      Membership.joins(:user).where(users: { email: }).find_each do |membership|
        membership.mark_undeliverable!(
          reason: "manual_suppression",
          event_at: Time.current,
          changed_by: current_user
        )
      end
    end
  end
end
