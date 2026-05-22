require "test_helper"

class ArchiveSearchAndPostingTest < ActionDispatch::IntegrationTest
  test "participant searches archived messages" do
    user = create_user(email: "search-reader@example.com")
    group = create_group(name: "Search List")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    match = create_archive_message(
      group:,
      subject: "pgsql phrase search",
      from_email: "alice@example.com",
      body_text: "This message discusses production archive search."
    )
    create_archive_message(group:, subject: "unrelated topic", body_text: "No matching terms here.")
    group.email_messages.create!(
      subject: "pending search result",
      from_email: "pending@example.com",
      body_text: "production archive search",
      body_digest: Digest::SHA256.hexdigest("production archive search"),
      status: :pending_moderation,
      received_at: Time.current
    )
    sign_in_as(user)

    get group_search_path(group), params: { q: "production archive" }

    assert_response :success
    assert_select "h2", "Search Search List mailing list"
    assert_select "a[href=?]", group_message_path(group, match), text: "pgsql phrase search"
    assert_no_match "pending search result", response.body
    assert_no_match "unrelated topic", response.body
  end

  test "participant posts a new web message" do
    user = create_user(email: "poster@example.com")
    group = create_group(name: "Posting List")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    sign_in_as(user)

    assert_difference -> { group.email_messages.count }, 1 do
      assert_difference -> { Email::DistributeMessageJob.jobs.size }, 1 do
        post group_post_path(group), params: {
          post: {
            subject: "Online post",
            body_text: "Posted from the web archive."
          }
        }
      end
    end

    message = group.email_messages.order(:created_at).last
    assert_redirected_to group_message_path(group, message)
    assert_predicate message, :archived?
    assert_equal user, message.author
    assert_equal "web", message.metadata["source"]
    assert_match(/\A<rubylist-web-.*@/, message.message_id)
  end

  test "participant replies from a message page into the same thread" do
    user = create_user(email: "reply-user@example.com")
    group = create_group(name: "Reply List")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    thread = group.message_threads.create!(subject: "Original topic", normalized_subject: "Original topic", last_message_at: 1.hour.ago)
    parent = create_archive_message(group:, thread:, subject: "Original topic", received_at: 1.hour.ago)
    sign_in_as(user)

    get group_new_message_reply_path(group, parent)
    assert_response :success
    assert_select "input[name='reply[subject]'][value=?]", "Re: Original topic"

    post group_message_replies_path(group, parent), params: {
      reply: {
        subject: "Re: Original topic",
        body_text: "Reply from the web interface."
      }
    }

    reply = group.email_messages.order(:created_at).last
    assert_redirected_to group_message_path(group, reply)
    assert_equal thread, reply.message_thread
    assert_equal parent.reply_message_id, reply.in_reply_to
    assert_includes reply.references_header, parent.reply_message_id
    assert_predicate reply, :archived?
  end

  test "web post follows moderation policy" do
    user = create_user(email: "moderated-poster@example.com")
    group = create_group(name: "Moderated Web")
    group.update!(moderation_policy: :moderate_all)
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    sign_in_as(user)

    assert_difference -> { ModerationRecord.pending.count }, 1 do
      assert_no_difference -> { Email::DistributeMessageJob.jobs.size } do
        post group_post_path(group), params: {
          post: {
            subject: "Needs review",
            body_text: "Please review this web post."
          }
        }
      end
    end

    message = group.email_messages.order(:created_at).last
    assert_redirected_to group_path(group)
    assert_predicate message, :pending_moderation?
    assert_predicate message, :moderation_pending?
  end

  test "non member cannot post to members only group" do
    user = create_user(email: "outsider@example.com")
    group = create_group(name: "Members Only")
    group.update!(archive_visibility: :public_archive)
    sign_in_as(user)

    assert_no_difference -> { group.email_messages.count } do
      post group_post_path(group), params: {
        post: {
          subject: "Denied",
          body_text: "This should not post."
        }
      }
    end

    assert_response :unprocessable_entity
    assert_match "sender is not an active member", response.body
  end
end
