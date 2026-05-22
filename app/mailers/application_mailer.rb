class ApplicationMailer < ActionMailer::Base
  default from: -> { Rails.application.config.x.system_mail_from },
    content_type: "text/plain; charset=UTF-8"

  layout "mailer"
end
