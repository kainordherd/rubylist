class GroupMailer < ApplicationMailer
  def discussion_message(delivery_record_id, unsubscribe_token)
    @delivery_record = DeliveryRecord.includes(:user, :membership, email_message: [ :discussion_group, :email_attachments ]).find(delivery_record_id)
    @message = @delivery_record.email_message
    @group = @message.discussion_group
    @attachments = @message.email_attachments.accepted
    @unsubscribe_token = unsubscribe_token

    headers Email::ListHeaders.new(
      message: @message,
      delivery_record: @delivery_record,
      unsubscribe_token:
    ).to_h
    headers["Message-ID"] = @message.reply_message_id
    headers["In-Reply-To"] = @message.in_reply_to if @message.in_reply_to.present?
    headers["References"] = @message.references_header.join(" ") if @message.references_header.any?
    headers["X-PM-Message-Stream"] = Rails.application.config.x.postmark_discussion_message_stream
    headers["X-PM-Metadata-delivery-record-id"] = @delivery_record.id.to_s

    mail(
      to: @delivery_record.recipient_email,
      from: list_from_address,
      reply_to: @group.posting_address,
      subject: formatted_subject(@message.subject)
    )
  end

  def membership_invitation(membership)
    @membership = membership
    @group = membership.discussion_group

    headers["X-PM-Message-Stream"] = Rails.application.config.x.postmark_system_message_stream
    mail(
      to: membership.user.email,
      from: Rails.application.config.x.notifications_mail_from,
      reply_to: @group.posting_address,
      subject: "Invitation to #{@group.name}"
    )
  end

  private

  def list_from_address
    email_address_with_name(@group.posting_address, header_text("#{@message.author_label} via #{@group.name}"))
  end

  def formatted_subject(subject)
    return header_text(subject) unless @group.subject_prefix_enabled?

    prefix = "[#{header_text(@group.subject_prefix)}]"
    sanitized_subject = header_text(subject)
    sanitized_subject.start_with?(prefix) ? sanitized_subject : "#{prefix} #{sanitized_subject}"
  end

  def header_text(value)
    value.to_s.gsub(/[\r\n]+/, " ").strip
  end
end
