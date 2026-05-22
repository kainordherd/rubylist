require "test_helper"

class AdminModerationTest < ActionDispatch::IntegrationTest
  test "admin can view moderation history" do
    admin = create_user(email: "moderation-admin@example.com", role: :admin)
    record = create_moderation_record(status: :approved, moderator: admin, reason: "looks good")
    sign_in_as(admin)

    get admin_moderation_index_path(status: "approved")

    assert_response :success
    assert_includes response.body, record.email_message.subject
    assert_includes response.body, "Approved"
    assert_includes response.body, "looks good"
    assert_includes response.body, admin.email
  end

  test "admin duplicate moderation submit redirects with already decided notice" do
    admin = create_user(email: "duplicate-admin@example.com", role: :admin)
    record = create_moderation_record(status: :approved, moderator: admin, reason: "done")
    sign_in_as(admin)

    assert_no_difference -> { Email::DistributeMessageJob.jobs.size } do
      patch admin_moderation_path(record), params: { decision: "rejected", reason: "late" }
    end

    assert_redirected_to admin_moderation_index_path(status: "pending")
    assert_equal "Moderation record was already decided.", flash[:notice]
    assert_predicate record.reload, :approved?
  end

  private

  def create_moderation_record(status:, moderator:, reason:)
    group = create_group(name: "Moderation Ops", posting_address: "moderation-ops@example.com")
    message = group.email_messages.create!(
      subject: "Moderated topic",
      from_email: "sender@example.com",
      body_text: "body",
      body_digest: Digest::SHA256.hexdigest("body"),
      status: :archived,
      moderation_status: :moderation_approved,
      received_at: Time.current,
      archived_at: Time.current
    )
    group.moderation_records.create!(
      email_message: message,
      status:,
      moderator:,
      reason:,
      decided_at: Time.current
    )
  end
end
