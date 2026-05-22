require "test_helper"

class AdminGroupsTest < ActionDispatch::IntegrationTest
  test "new admin group form renders against admin groups route" do
    admin = create_user(email: "admin@example.com", role: :admin)
    sign_in_as(admin)

    get new_admin_group_path

    assert_response :success
    assert_select "form[action=?]", admin_groups_path
  end

  test "edit admin group form renders against admin group route" do
    admin = create_user(email: "admin@example.com", role: :admin)
    group = create_group(name: "Operations")
    sign_in_as(admin)

    get edit_admin_group_path(group)

    assert_response :success
    assert_select "form[action=?]", admin_group_path(group)
    assert_select "input[name=?][value=?]", "_method", "patch"
  end

  test "admin group creation makes creator an owner" do
    admin = create_user(email: "admin@example.com", role: :admin)
    sign_in_as(admin)

    assert_difference -> { DiscussionGroup.count }, 1 do
      assert_difference -> { Membership.owner.active.count }, 1 do
        post admin_groups_path, params: {
          discussion_group: {
            name: "Operations",
            slug: "operations",
            description: "Operational discussion",
            status: "active",
            visibility: "listed",
            posting_policy: "members_only",
            moderation_policy: "no_moderation",
            archive_visibility: "members_only_archive",
            subject_prefix_enabled: "1",
            subject_prefix: "Operations",
            max_attachment_bytes: 10.megabytes,
            allowed_attachment_types: "text/plain\napplication/pdf"
          }
        }
      end
    end

    group = DiscussionGroup.find_by!(slug: "operations")
    membership = group.memberships.find_by!(user: admin)

    assert_redirected_to admin_group_path(group)
    assert_predicate membership, :owner?
    assert_predicate membership, :active?
    assert membership.delivery_enabled?
    assert_equal admin, group.created_by
    assert_equal "operations@#{Rails.application.config.x.inbound_mail_domain}", group.posting_address
    assert AuditLog.where(action: "discussion_group.create", auditable: group).exists?
    assert AuditLog.where(action: "membership.owner_created", auditable: membership).exists?
  end
end
