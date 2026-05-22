class User < ApplicationRecord
  normalizes :email, with: ->(email) { email.to_s.strip.downcase }

  enum :role, { member: 0, admin: 1 }
  enum :status, { active: 0, suspended: 1, closed: 2 }

  has_many :memberships, dependent: :restrict_with_exception
  has_many :discussion_groups, through: :memberships
  has_many :auth_challenges, dependent: :destroy
  has_many :authored_email_messages, class_name: "EmailMessage", foreign_key: :author_id, inverse_of: :author, dependent: :nullify

  validates :email, presence: true, uniqueness: { case_sensitive: false },
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :display_name, length: { maximum: 120 }, allow_blank: true

  def name_for_display
    display_name.presence || email
  end
end
