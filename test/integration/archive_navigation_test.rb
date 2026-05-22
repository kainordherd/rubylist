require "test_helper"

class ArchiveNavigationTest < ActionDispatch::IntegrationTest
  test "group page is an archive landing page for participants" do
    user = create_user(email: "reader@example.com")
    group = create_group(name: "Ruby Core")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    message = create_archive_message(group:, subject: "hdparm update", received_at: Time.zone.local(2026, 5, 22, 11, 54))
    group.email_messages.create!(
      subject: "pending",
      from_email: "pending@example.com",
      body_text: "pending",
      body_digest: SecureRandom.hex(16),
      status: :pending_moderation,
      received_at: Time.zone.local(2026, 5, 23, 11, 54)
    )
    sign_in_as(user)

    get group_path(group)

    assert_response :success
    assert_select "h2", "Ruby Core mailing list"
    assert_select ".archive-nav a", "latest"
    assert_select ".archive-message-list a[href=?]", group_message_path(group, message), text: "hdparm update"
    assert_select ".archive-message-list", text: /pending/, count: 0
    assert_select ".archive-month-grid a[href=?]", group_archive_month_path(group, 2026, 5), text: "1"
  end

  test "message page uses mail headers and archive navigation" do
    user = create_user(email: "thread-reader@example.com")
    group = create_group(name: "Thread List")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    thread = group.message_threads.create!(subject: "hdparm update", normalized_subject: "hdparm update", last_message_at: Time.zone.local(2026, 5, 22, 12, 5))
    first = create_archive_message(group:, thread:, subject: "hdparm update", from_name: "Alice", from_email: "alice@example.com", received_at: Time.zone.local(2026, 5, 22, 11, 54))
    reply = create_archive_message(group:, thread:, subject: "Re: hdparm update", from_name: "Tethys Plex", from_email: "tethysplex@gmail.com", received_at: Time.zone.local(2026, 5, 22, 12, 5), in_reply_to: first.message_id)
    sign_in_as(user)

    get group_message_path(group, reply)

    assert_response :success
    assert_select ".archive-nav a[href=?]", group_message_path(group, first), text: "prev"
    assert_select ".archive-nav a[href=?]", group_thread_path(group, thread), text: "thread"
    assert_select ".archive-nav a[href=?]", group_archive_month_path(group, 2026, 5), text: "month"
    assert_select "pre.message-headers", text: /From: Tethys Plex <tethysplex@gmail.com>/
    assert_select "pre.message-headers", text: /Subject: Re: hdparm update/
    assert_select "dl", count: 0
    assert_no_match "Status", response.body
    assert_no_match "Distributed", response.body
  end

  test "month archive and thread pages are reachable from archive navigation" do
    user = create_user(email: "month-reader@example.com")
    group = create_group(name: "Month List")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    thread = group.message_threads.create!(subject: "Release notes", normalized_subject: "release notes", last_message_at: Time.zone.local(2026, 5, 24, 10, 0))
    message = create_archive_message(group:, thread:, subject: "Release notes", received_at: Time.zone.local(2026, 5, 24, 10, 0))
    sign_in_as(user)

    get group_archive_month_path(group, 2026, 5)
    assert_response :success
    assert_select "h2", "Month List mailing list - 2026/05"
    assert_select "a[href=?]", group_message_path(group, message), text: "Release notes"

    get group_thread_path(group, thread)
    assert_response :success
    assert_select "h2", "Release notes"
    assert_select "a[href=?]", group_message_path(group, message), text: "Release notes"
    assert_select ".archive-nav a[href=?]", group_archive_month_path(group, 2026, 5), text: "month"
  end
end
