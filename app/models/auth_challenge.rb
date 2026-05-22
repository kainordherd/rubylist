class AuthChallenge < ApplicationRecord
  enum :login_method, { magic_link: 0, verification_code: 1 }

  belongs_to :user, optional: true

  normalizes :email, with: ->(email) { email.to_s.strip.downcase }

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :login_method, :expires_at, presence: true
  validates :max_uses, numericality: { greater_than: 0 }
  validates :uses_count, numericality: { greater_than_or_equal_to: 0 }
  validate :has_expected_secret

  scope :expired, -> { where("expires_at < ?", Time.current) }

  def expired?
    expires_at <= Time.current
  end

  def consumed?
    consumed_at.present? || uses_count >= max_uses
  end

  def usable?
    !expired? && !consumed?
  end

  def consume!(ip:, user_agent:)
    with_lock do
      raise ActiveRecord::RecordInvalid.new(self) unless usable?

      update!(
        uses_count: uses_count + 1,
        consumed_at: Time.current,
        consumed_ip: ip,
        consumed_user_agent: user_agent
      )
    end
  end

  private

  def has_expected_secret
    if magic_link? && token_digest.blank?
      errors.add(:token_digest, "is required for magic link login")
    elsif verification_code? && code_digest.blank?
      errors.add(:code_digest, "is required for verification code login")
    end
  end
end
