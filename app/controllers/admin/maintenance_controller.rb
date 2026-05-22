module Admin
  class MaintenanceController < ApplicationController
    def cleanup_auth_challenges
      jid = Auth::CleanupExpiredChallengesJob.perform_async
      record_enqueue!("Auth::CleanupExpiredChallengesJob", jid)
      redirect_to admin_system_path, notice: "Expired authentication challenge cleanup queued."
    end

    def cleanup_webhook_events
      jid = Email::CleanupOldWebhookEventsJob.perform_async
      record_enqueue!("Email::CleanupOldWebhookEventsJob", jid)
      redirect_to admin_system_path, notice: "Old webhook event cleanup queued."
    end

    def recover_delivery_queue
      jid = Email::RecoverDeliveryQueueJob.perform_async
      record_enqueue!("Email::RecoverDeliveryQueueJob", jid)
      redirect_to admin_system_path, notice: "Delivery queue recovery queued."
    end

    def replay_webhook_events
      jid = Email::ReplayWebhookEventsJob.perform_async
      record_enqueue!("Email::ReplayWebhookEventsJob", jid)
      redirect_to admin_system_path, notice: "Webhook replay recovery queued."
    end

    private

    def record_enqueue!(job_class, jid)
      audit!("maintenance.enqueue", metadata: { job_class:, jid: })
      OperationLog.record!(
        component: "admin.maintenance",
        message: "maintenance job enqueued",
        metadata: {
          job_class:,
          jid:,
          actor_id: current_user.id
        }
      )
    end
  end
end
