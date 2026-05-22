class EmailMessage < ApplicationRecord
  enum :status, {
    archived: 0,
    pending_moderation: 1,
    rejected: 2,
    distributing: 3,
    distributed: 4
  }
  enum :moderation_status, {
    moderation_not_required: 0,
    moderation_pending: 1,
    moderation_approved: 2,
    moderation_rejected: 3
  }

  belongs_to :discussion_group
  belongs_to :message_thread, optional: true
  belongs_to :author, class_name: "User", optional: true
  belongs_to :membership, optional: true
  has_many :email_attachments, dependent: :destroy
  has_many :delivery_records, dependent: :destroy
  has_many :moderation_records, dependent: :destroy

  validates :subject, :from_email, :body_text, :body_digest, :received_at, presence: true
  validates :from_email, format: { with: URI::MailTo::EMAIL_REGEXP }

  scope :recent_first, -> { order(received_at: :desc, id: :desc) }
  scope :in_archive, -> { where(status: [ statuses[:archived], statuses[:distributed] ]) }

  def author_label
    from_name.presence || author&.name_for_display || from_email
  end

  def reply_message_id
    message_id.presence || "<rubylist-#{id}@#{Rails.application.config.x.mail_domain}>"
  end
end
