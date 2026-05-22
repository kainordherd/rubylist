module Email
  class ListHeaders
    def initialize(message:, delivery_record:, unsubscribe_token:)
      @message = message
      @delivery_record = delivery_record
      @unsubscribe_token = unsubscribe_token
    end

    def to_h
      group = message.discussion_group
      archive_url = Rails.application.routes.url_helpers.group_message_url(group, message, **url_options)
      unsubscribe_url = Rails.application.routes.url_helpers.unsubscribe_url(unsubscribe_token, **url_options)

      {
        "List-Id" => "#{group.name} <#{group.list_id}>",
        "List-Post" => "<mailto:#{group.posting_address}>",
        "List-Archive" => "<#{archive_url}>",
        "List-Unsubscribe" => "<#{unsubscribe_url}>, <mailto:#{group.posting_address}?subject=#{ERB::Util.url_encode("unsubscribe")}>",
        "List-Unsubscribe-Post" => "List-Unsubscribe=One-Click",
        "X-Rubylist-Delivery-ID" => delivery_record.id.to_s
      }
    end

    private

    attr_reader :message, :delivery_record, :unsubscribe_token

    def url_options
      uri = URI(Rails.application.config.x.app_url)
      options = { host: uri.host || "localhost", protocol: "#{uri.scheme || "http"}://" }
      options[:port] = uri.port if uri.port && ![ 80, 443 ].include?(uri.port)
      options
    end
  end
end
