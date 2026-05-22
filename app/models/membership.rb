class Membership < ApplicationRecord
  enum :role, { participant: 0, moderator: 1, owner: 2 }
  enum :status, {
    active: 0,
    invited: 1,
    left: 2,
    suspended: 3,
    removed: 4,
    paused: 5,
    undeliverable: 6
  }

  belongs_to :discussion_group
  belongs_to :user
  belongs_to :invited_by, class_name: "User", optional: true
  belongs_to :changed_by, class_name: "User", optional: true
  has_many :email_messages, dependent: :nullify
  has_many :delivery_records, dependent: :restrict_with_exception
  has_many :moderation_records, dependent: :nullify
  has_many :unsubscribe_tokens, dependent: :destroy

  validates :user_id, uniqueness: { scope: :discussion_group_id }

  scope :deliverable, -> { active.where(delivery_enabled: true) }

  def can_post?
    active? && !suspended? && !removed?
  end

  def moderator_or_owner?
    moderator? || owner?
  end

  def pause_delivery!(reason:, event_at: Time.current, changed_by: nil)
    attributes = {
      status: :paused,
      delivery_enabled: false,
      last_delivery_status: reason,
      last_delivery_event_at: event_at
    }
    attributes[:changed_by] = changed_by if changed_by
    update!(attributes)
  end

  def mark_undeliverable!(reason:, event_at: Time.current, changed_by: nil)
    attributes = {
      status: :undeliverable,
      delivery_enabled: false,
      last_delivery_status: reason,
      last_delivery_event_at: event_at
    }
    attributes[:changed_by] = changed_by if changed_by
    update!(attributes)
  end
end
