module Email
  class RecipientResolver
    Route = Data.define(
      :kind,
      :group,
      :groups,
      :command,
      :token,
      :matched_addresses,
      :unknown_addresses,
      :affected_recipients,
      :reason
    )
    Recipient = Data.define(:address, :slug, :tag, :command, :token, :group, :inbound_domain)

    def initialize(addresses)
      @addresses = Array(addresses).map { |address| address.to_s.downcase.strip }.compact_blank.uniq
    end

    def call
      return unknown_route("no inbound recipients") if recipients.empty?
      return multiple_group_route if matched_groups.many?
      return unknown_route("unknown inbound recipients") if unknown_inbound_recipients.any?
      return unknown_route("no active discussion group for inbound recipients") if matched_recipients.empty?

      route_for_group(matched_groups.sole)
    end

    private

    attr_reader :addresses

    def recipients
      @recipients ||= addresses.map { |address| recipient_for(address) }
    end

    def matched_recipients
      @matched_recipients ||= recipients.select(&:group)
    end

    def matched_groups
      @matched_groups ||= matched_recipients.map(&:group).uniq
    end

    def unknown_inbound_recipients
      @unknown_inbound_recipients ||= recipients.select { |recipient| recipient.inbound_domain && recipient.group.nil? }
    end

    def route_for_group(group)
      group_recipients = matched_recipients.select { |recipient| recipient.group == group }
      unknown_command = group_recipients.find { |recipient| recipient.command == :unknown }
      return unknown_route("unknown plus-address command", group:, token: unknown_command&.token) if unknown_command

      moderation = group_recipients.find { |recipient| recipient.command == :moderation }
      return route(:moderation, group:, command: :moderation, token: moderation.token, reason: "moderation command") if moderation

      unsubscribe = group_recipients.find { |recipient| recipient.command == :unsubscribe }
      return route(:unsubscribe, group:, command: :unsubscribe, token: unsubscribe.token, reason: "unsubscribe command") if unsubscribe

      thread = group_recipients.find { |recipient| recipient.token.present? && recipient.command == :post }
      route(:post, group:, command: :post, token: thread&.token, reason: "discussion post")
    end

    def multiple_group_route
      route(
        :multiple_groups,
        group: matched_groups.first,
        groups: matched_groups,
        reason: "message addressed to multiple discussion groups"
      )
    end

    def unknown_route(reason, group: nil, token: nil)
      route(:unknown, group:, token:, reason:)
    end

    def route(kind, group: nil, groups: nil, command: nil, token: nil, reason:)
      groups ||= group ? [ group ] : []
      Route.new(
        kind,
        group,
        groups,
        command,
        token,
        matched_recipients.map(&:address),
        unknown_inbound_recipients.map(&:address),
        addresses,
        reason
      )
    end

    def recipient_for(address)
      local_part, domain = address.split("@", 2)
      inbound_domain = domain.to_s.casecmp?(inbound_domain_name)
      slug, tag = local_part.to_s.split("+", 2)
      command, token = command_from_tag(tag)
      group = DiscussionGroup.active.find_by(slug:) if inbound_domain && slug.present?

      Recipient.new(address, slug, tag, command, token, group, inbound_domain)
    end

    def command_from_tag(tag)
      case tag.to_s
      when ""
        [ :post, nil ]
      when /\A(?:unsubscribe|leave)(?:-(.+))?\z/i
        [ :unsubscribe, Regexp.last_match(1) ]
      when /\Amoderate-(.+)\z/i
        [ :moderation, Regexp.last_match(1) ]
      when /\Athread-(.+)\z/i
        [ :post, Regexp.last_match(1) ]
      else
        [ :unknown, tag ]
      end
    end

    def inbound_domain_name
      Rails.application.config.x.inbound_mail_domain.to_s.downcase
    end
  end
end
