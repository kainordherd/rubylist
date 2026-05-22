module Email
  class UnsubscribeTokenIssuer
    def initialize(membership:, delivery_record: nil, purpose: :list_unsubscribe)
      @membership = membership
      @delivery_record = delivery_record
      @purpose = purpose
    end

    def call
      expire_prior_delivery_tokens!
      raw = SecureRandom.hex(32)
      token = membership.unsubscribe_tokens.create!(
        delivery_record:,
        purpose:,
        token_digest: Auth::Secrets.digest(raw),
        expires_at: 90.days.from_now
      )
      [ token, raw ]
    end

    private

    attr_reader :membership, :delivery_record, :purpose

    def expire_prior_delivery_tokens!
      return unless delivery_record

      membership.unsubscribe_tokens
        .where(delivery_record:, purpose:)
        .where(used_at: nil)
        .where("expires_at IS NULL OR expires_at > ?", Time.current)
        .update_all(expires_at: Time.current)
    end
  end
end
