module Email
  class SenderAuthorizer
    Result = Data.define(:allowed, :moderation_required, :reason, :user, :membership)

    def initialize(parsed_message, group:)
      @parsed_message = parsed_message
      @group = group
    end

    def call
      user = User.find_by(email: parsed_message.from_email)
      membership = user && group.memberships.find_by(user:)

      return denied("sender account is suspended", user:, membership:) if user&.suspended? || user&.closed?

      case group.posting_policy
      when "moderators_only"
        return allowed(user:, membership:) if user&.admin? || membership&.moderator_or_owner?
        denied("only group moderators may post", user:, membership:)
      when "members_only"
        return allowed(user:, membership:) if membership&.can_post?
        denied("sender is not an active member", user:, membership:)
      when "moderated_non_members"
        return allowed(user:, membership:) if membership&.can_post?
        Result.new(true, true, "non-member requires moderation", user, membership)
      else
        denied("unsupported posting policy", user:, membership:)
      end
    end

    private

    attr_reader :parsed_message, :group

    def allowed(user:, membership:)
      moderation = group.moderation_policy_moderate_all? ||
        group.moderation_policy_moderate_first_post? && first_post?(membership)
      Result.new(true, moderation, moderation ? "moderation required by policy" : nil, user, membership)
    end

    def denied(reason, user:, membership:)
      Result.new(false, false, reason, user, membership)
    end

    def first_post?(membership)
      return true unless membership

      !EmailMessage.distributed.exists?(membership:)
    end
  end
end
