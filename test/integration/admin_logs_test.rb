require "test_helper"

class AdminLogsTest < ActionDispatch::IntegrationTest
  test "admin can view audit logs" do
    admin = create_user(email: "audit-admin@example.com", role: :admin)
    AuditLog.record!(
      action: "test.audit",
      actor: admin,
      metadata: { component: "test" }
    )
    sign_in_as(admin)

    get admin_audit_logs_path

    assert_response :success
    assert_includes response.body, "test.audit"
    assert_includes response.body, "audit-admin@example.com"
  end

  test "admin can view operation logs" do
    admin = create_user(email: "operation-admin@example.com", role: :admin)
    OperationLog.record!(
      component: "test",
      severity: :warning,
      message: "operator visible event",
      metadata: { record_id: 123 }
    )
    sign_in_as(admin)

    get admin_operation_logs_path

    assert_response :success
    assert_includes response.body, "operator visible event"
    assert_includes response.body, "Warning"
  end

  test "regular user cannot view admin logs" do
    user = create_user(email: "regular@example.com")
    sign_in_as(user)

    get admin_audit_logs_path
    assert_redirected_to root_path

    get admin_operation_logs_path
    assert_redirected_to root_path
  end
end
