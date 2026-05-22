module ApplicationHelper
  MONTH_NAMES = Date::ABBR_MONTHNAMES.freeze
  WEEKDAY_NAMES = %w[Mon Tue Wed Thu Fri Sat Sun].freeze

  def archive_month_names
    MONTH_NAMES
  end

  def archive_weekday_names
    WEEKDAY_NAMES
  end

  def archive_nav_item(label, path = nil)
    if path
      safe_join([ "[", link_to(label, path), "]" ])
    else
      tag.span("[#{label}]", class: "archive-nav-disabled")
    end
  end

  def archive_message_headers(message)
    lines = []
    lines << "Message-ID: #{message.message_id}" if message.message_id.present?
    lines << "Date: #{message.received_at.rfc2822}"
    lines << "From: #{format_mailbox(message.from_name, message.from_email)}"
    lines << "To: #{message.to_addresses.join(", ")}" if message.to_addresses.any?
    lines << "Cc: #{message.cc_addresses.join(", ")}" if message.cc_addresses.any?
    lines << "Subject: #{message.subject}"
    lines << "In-Reply-To: #{message.in_reply_to}" if message.in_reply_to.present?
    lines.join("\n")
  end

  def format_mailbox(name, email)
    return email if name.blank?
    return email if name.to_s.casecmp(email.to_s).zero?

    "#{name} <#{email}>"
  end

  def archive_date_stamp(message)
    message.received_at.strftime("%Y/%m/%d %H:%M")
  end

  def archive_month_title(date)
    date.strftime("%Y/%m")
  end
end
