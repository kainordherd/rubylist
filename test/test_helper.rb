ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "sidekiq/testing"

Sidekiq::Testing.fake!

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: 1)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    setup do
      Sidekiq::Worker.clear_all
      ActionMailer::Base.deliveries.clear
    end

    def create_user(email: "user@example.com", role: :member)
      User.create!(email:, role:, status: :active)
    end

    def create_group(name: "Engineering", posting_address: nil)
      slug = name.parameterize
      posting_address ||= "#{slug}@#{Rails.application.config.x.inbound_mail_domain}"
      DiscussionGroup.create!(
        name:,
        slug:,
        posting_address:,
        list_id: "#{slug}.#{Rails.application.config.x.inbound_mail_domain}",
        created_by: create_user(email: "admin-#{SecureRandom.hex(4)}@example.com", role: :admin),
        allowed_attachment_types: Email::AttachmentStore::DEFAULT_ALLOWED_TYPES
      )
    end

    def create_archive_message(group:, thread: nil, subject:, from_name: "Sender", from_email: "sender@example.com", received_at: Time.current, in_reply_to: nil, body_text: nil)
      message = group.email_messages.create!(
        message_thread: thread,
        subject:,
        from_name:,
        from_email:,
        to_addresses: [ group.posting_address ],
        message_id: "<#{SecureRandom.uuid}@example.com>",
        in_reply_to:,
        body_text: body_text.presence || "Archive body for #{subject}",
        body_digest: ::Digest::SHA256.hexdigest(body_text.presence || "Archive body for #{subject}"),
        status: :distributed,
        received_at:,
        archived_at: received_at
      )
      thread&.touch_from_message!(message)
      message
    end

    def sign_in_as(user)
      raw_token = "test-login-#{SecureRandom.hex(16)}"
      user.auth_challenges.create!(
        email: user.email,
        login_method: :magic_link,
        token_digest: Auth::Secrets.digest(raw_token),
        expires_at: 15.minutes.from_now,
        requested_ip: "127.0.0.1",
        requested_user_agent: "test"
      )

      get magic_login_path(raw_token)
    end
  end
end
