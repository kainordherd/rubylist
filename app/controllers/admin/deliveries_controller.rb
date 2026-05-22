module Admin
  class DeliveriesController < ApplicationController
    def index
      @status = params[:status].to_s
      @deliveries = DeliveryRecord
        .includes(:discussion_group, :user, :email_message)
        .order(updated_at: :desc, id: :desc)
      @deliveries = @deliveries.where(status: DeliveryRecord.statuses.fetch(@status)) if DeliveryRecord.statuses.key?(@status)
      @deliveries = @deliveries.limit(200)
    end

    def retry
      delivery = DeliveryRecord.find(params[:id])
      delivery.requeue!(reset_attempts: true)
      Email::DeliverMessageToMemberJob.perform_async(delivery.id)
      audit!("delivery.retry", auditable: delivery, metadata: { email_message_id: delivery.email_message_id })
      redirect_back fallback_location: admin_deliveries_path, notice: "Delivery retry queued."
    end
  end
end
