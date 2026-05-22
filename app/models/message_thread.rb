class MessageThread < ApplicationRecord
  belongs_to :discussion_group
  has_many :email_messages, dependent: :nullify

  validates :subject, :normalized_subject, presence: true

  def touch_from_message!(message)
    update!(
      last_message_at: message.received_at,
      messages_count: email_messages.count
    )
  end
end
