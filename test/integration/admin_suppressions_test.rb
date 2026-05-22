require "test_helper"

class AdminSuppressionsTest < ActionDispatch::IntegrationTest
  test "admin can list suppressions" do
    admin = create_user(email: "suppression-admin@example.com", role: :admin)
    Suppression.create!(
      email: "blocked@example.com",
      reason: :manual,
      status: :active,
      source: "admin",
      occurred_at: Time.current,
      details: { "note" => "manual block" }
    )
    sign_in_as(admin)

    get admin_suppressions_path

    assert_response :success
    assert_includes response.body, "blocked@example.com"
    assert_includes response.body, "manual block"
  end

  test "admin can create manual suppression and mark matching memberships undeliverable" do
    admin = create_user(email: "manual-suppression-admin@example.com", role: :admin)
    group = create_group(name: "Suppression Ops", posting_address: "suppression-ops@example.com")
    user = create_user(email: "suppress-me@example.com")
    membership = group.memberships.create!(user:, status: :active, joined_at: Time.current)
    sign_in_as(admin)

    assert_difference -> { Suppression.active.count }, 1 do
      post admin_suppressions_path, params: { email: user.email, note: "requested by recipient" }
    end

    suppression = Suppression.find_by!(email: user.email, status: :active)
    assert_redirected_to admin_suppressions_path
    assert_predicate membership.reload, :undeliverable?
    assert_not membership.delivery_enabled?
    assert_equal "manual_suppression", membership.last_delivery_status
    assert_equal admin, membership.changed_by
    assert_equal "requested by recipient", suppression.details["note"]
    assert AuditLog.where(action: "suppression.create", auditable: suppression).exists?
  end

  test "admin can resolve suppression without reactivating memberships" do
    admin = create_user(email: "resolve-suppression-admin@example.com", role: :admin)
    user = create_user(email: "resolve-me@example.com")
    group = create_group(name: "Resolve Suppression", posting_address: "resolve-suppression@example.com")
    membership = group.memberships.create!(user:, status: :undeliverable, delivery_enabled: false, joined_at: Time.current)
    suppression = Suppression.create!(
      email: user.email,
      reason: :hard_bounce,
      status: :active,
      source: "postmark",
      occurred_at: Time.current,
      details: {}
    )
    sign_in_as(admin)

    patch resolve_admin_suppression_path(suppression), params: { note: "address repaired" }

    suppression.reload
    assert_redirected_to admin_suppressions_path
    assert_predicate suppression, :resolved?
    assert_equal "address repaired", suppression.details["resolution_note"]
    assert_predicate membership.reload, :undeliverable?
    assert AuditLog.where(action: "suppression.resolve", auditable: suppression).exists?
  end
end
