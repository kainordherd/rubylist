require "test_helper"

class AdminMaintenanceTest < ActionDispatch::IntegrationTest
  test "admin can enqueue expired challenge cleanup" do
    admin = create_user(email: "maintenance-admin@example.com", role: :admin)
    sign_in_as(admin)

    assert_difference -> { Auth::CleanupExpiredChallengesJob.jobs.size }, 1 do
      assert_difference -> { AuditLog.where(action: "maintenance.enqueue").count }, 1 do
        assert_difference -> { OperationLog.where(component: "admin.maintenance").count }, 1 do
          post admin_maintenance_cleanup_auth_challenges_path
        end
      end
    end

    assert_redirected_to admin_system_path
    assert_equal "Auth::CleanupExpiredChallengesJob", AuditLog.where(action: "maintenance.enqueue").last.metadata["job_class"]
  end

  test "admin can enqueue old webhook cleanup" do
    admin = create_user(email: "webhook-maintenance-admin@example.com", role: :admin)
    sign_in_as(admin)

    assert_difference -> { Email::CleanupOldWebhookEventsJob.jobs.size }, 1 do
      post admin_maintenance_cleanup_webhook_events_path
    end

    assert_redirected_to admin_system_path
    assert_equal "Email::CleanupOldWebhookEventsJob", AuditLog.where(action: "maintenance.enqueue").last.metadata["job_class"]
  end

  test "admin can enqueue delivery queue recovery" do
    admin = create_user(email: "delivery-maintenance-admin@example.com", role: :admin)
    sign_in_as(admin)

    assert_difference -> { Email::RecoverDeliveryQueueJob.jobs.size }, 1 do
      post admin_maintenance_recover_delivery_queue_path
    end

    assert_redirected_to admin_system_path
    assert_equal "Email::RecoverDeliveryQueueJob", AuditLog.where(action: "maintenance.enqueue").last.metadata["job_class"]
  end

  test "admin can enqueue webhook replay recovery" do
    admin = create_user(email: "webhook-replay-maintenance-admin@example.com", role: :admin)
    sign_in_as(admin)

    assert_difference -> { Email::ReplayWebhookEventsJob.jobs.size }, 1 do
      post admin_maintenance_replay_webhook_events_path
    end

    assert_redirected_to admin_system_path
    assert_equal "Email::ReplayWebhookEventsJob", AuditLog.where(action: "maintenance.enqueue").last.metadata["job_class"]
  end
end
