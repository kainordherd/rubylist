class UnsubscribeToken < ApplicationRecord
  enum :purpose, { list_unsubscribe: 0, manual_leave: 1 }

  belongs_to :membership
  belongs_to :delivery_record, optional: true

  validates :token_digest, presence: true, uniqueness: true

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def usable?
    used_at.blank? && !expired?
  end

  def use!(ip:, user_agent:)
    with_lock do
      raise ActiveRecord::RecordInvalid.new(self) unless usable?

      update!(used_at: Time.current, used_ip: ip, used_user_agent: user_agent)
    end
  end
end
