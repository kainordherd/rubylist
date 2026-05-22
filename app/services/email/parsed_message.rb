module Email
  ParsedMessage = Data.define(
    :postmark_inbound_id,
    :message_id,
    :subject,
    :from_email,
    :from_name,
    :reply_to_email,
    :to_addresses,
    :cc_addresses,
    :references,
    :in_reply_to,
    :body_text,
    :raw_headers,
    :received_at,
    :attachments,
    :auto_submitted
  )
end
