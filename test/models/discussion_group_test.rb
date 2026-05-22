require "test_helper"

class DiscussionGroupTest < ActiveSupport::TestCase
  test "posting address and list id are derived from slug and inbound domain" do
    group = create_group(name: "Platform Team", posting_address: "ignored@example.com")

    assert_equal "platform-team@#{Rails.application.config.x.inbound_mail_domain}", group.posting_address
    assert_equal "platform-team.#{Rails.application.config.x.inbound_mail_domain}", group.list_id
    assert_equal "platform-team+unsubscribe-token@#{Rails.application.config.x.inbound_mail_domain}", group.command_address("unsubscribe", "token")
  end

  test "posting address and list id are not regenerated on ordinary updates" do
    group = create_group(name: "Stable Address")
    original_address = group.posting_address
    original_list_id = group.list_id

    group.update!(description: "Updated description")

    assert_equal original_address, group.reload.posting_address
    assert_equal original_list_id, group.list_id
  end

  test "slug cannot be changed after creation" do
    group = create_group(name: "Immutable Address")

    group.slug = "changed-address"

    assert_not group.valid?
    assert_includes group.errors[:slug], "cannot be changed after creation"
    assert_equal "immutable-address@#{Rails.application.config.x.inbound_mail_domain}", group.posting_address
  end

  test "ensure_owner_membership creates an active owner membership" do
    admin = create_user(email: "owner@example.com", role: :admin)
    group = create_group(name: "Owners", posting_address: "owners@example.com")

    membership = group.ensure_owner_membership!(admin)

    assert_predicate membership, :owner?
    assert_predicate membership, :active?
    assert membership.delivery_enabled?
    assert_not_nil membership.joined_at
    assert_equal admin, membership.changed_by
  end

  test "ensure_owner_membership is idempotent" do
    admin = create_user(email: "existing-owner@example.com", role: :admin)
    group = create_group(name: "Existing Owners", posting_address: "existing-owners@example.com")
    invited_at = 2.days.ago

    existing = group.memberships.create!(
      user: admin,
      role: :participant,
      status: :invited,
      delivery_enabled: false,
      joined_at: invited_at,
      left_at: 1.day.ago,
      suspended_at: 1.day.ago,
      removed_at: 1.day.ago
    )

    membership = group.ensure_owner_membership!(admin)

    assert_equal existing.id, membership.id
    assert_equal 1, group.memberships.where(user: admin).count
    assert_predicate membership, :owner?
    assert_predicate membership, :active?
    assert membership.delivery_enabled?
    assert_equal invited_at.to_i, membership.joined_at.to_i
    assert_nil membership.left_at
    assert_nil membership.suspended_at
    assert_nil membership.removed_at
  end
end
