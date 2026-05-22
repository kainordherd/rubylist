class ModerationRecord < ApplicationRecord
  enum :status, { pending: 0, approved: 1, rejected: 2 }

  belongs_to :discussion_group
  belongs_to :email_message
  belongs_to :membership, optional: true
  belongs_to :moderator, class_name: "User", optional: true

  validates :status, presence: true

  def decide!(moderator:, status:, reason:)
    update!(moderator:, status:, reason:, decided_at: Time.current)
  end
end
