require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Rubylist
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
    config.active_job.queue_adapter = :sidekiq
    mail_domain = ENV.fetch("MAIL_DOMAIN", "localhost")
    config.x.app_url = ENV.fetch("APP_URL", "http://localhost:3000")
    config.x.mail_domain = mail_domain
    config.x.inbound_mail_domain = ENV.fetch("INBOUND_MAIL_DOMAIN", mail_domain)
    config.x.system_mail_from = ENV.fetch("SYSTEM_MAIL_FROM", "Rubylist <system@#{mail_domain}>")
    config.x.login_mail_from = ENV.fetch("LOGIN_MAIL_FROM", "Rubylist Login <login@#{mail_domain}>")
    config.x.notifications_mail_from = ENV.fetch("NOTIFICATIONS_MAIL_FROM", "Rubylist Notifications <notifications@#{mail_domain}>")
    config.x.postmark_message_stream = ENV.fetch("POSTMARK_MESSAGE_STREAM", "outbound")
    config.x.postmark_system_message_stream = ENV.fetch("POSTMARK_SYSTEM_MESSAGE_STREAM", config.x.postmark_message_stream)
    config.x.postmark_discussion_message_stream = ENV.fetch("POSTMARK_DISCUSSION_MESSAGE_STREAM", config.x.postmark_message_stream)
  end
end
