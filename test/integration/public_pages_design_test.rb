require "test_helper"

class PublicPagesDesignTest < ActionDispatch::IntegrationTest
  test "groups index is a mailing list directory" do
    user = create_user(email: "directory-reader@example.com")
    group = create_group(name: "Directory List")
    group.update!(description: "Public discussion archive")
    group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    create_archive_message(group:, subject: "Directory entry")
    sign_in_as(user)

    get groups_path

    assert_response :success
    assert_select "body.archive"
    assert_select "h2", "Rubylist mailing lists"
    assert_select "a[href=?]", group_path(group), text: "Directory List mailing list"
    assert_match "1 message", response.body
    assert_no_match "Posting", response.body
  end

  test "login page uses archive surface" do
    get login_path

    assert_response :success
    assert_select "body.archive"
    assert_select "h2", "Rubylist login"
    assert_select "fieldset", count: 0
    assert_select "form.archive-form", count: 2
  end

  test "unsubscribe pages use archive surface" do
    user = create_user(email: "leave-me@example.com")
    group = create_group(name: "Leave List")
    membership = group.memberships.create!(user:, role: :participant, status: :active, joined_at: Time.current)
    raw_token = "leave-#{SecureRandom.hex(8)}"
    membership.unsubscribe_tokens.create!(token_digest: Auth::Secrets.digest(raw_token), purpose: :manual_leave)

    get unsubscribe_path(raw_token)

    assert_response :success
    assert_select "body.archive"
    assert_select "h2", "Leave Leave List mailing list"
    assert_match "Delivery to leave-me@example.com will stop", response.body

    get unsubscribe_path("missing")

    assert_response :not_found
    assert_select "body.archive"
    assert_select "h2", "Invalid unsubscribe link"
  end
end
