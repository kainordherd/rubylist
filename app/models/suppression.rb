class Suppression < ApplicationRecord
  enum :reason, { hard_bounce: 0, spam_complaint: 1, manual: 2, postmark_suppression: 3 }
  enum :status, { active: 0, resolved: 1 }

  normalizes :email, with: ->(email) { email.to_s.strip.downcase }

  validates :email, :reason, :occurred_at, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }
end
