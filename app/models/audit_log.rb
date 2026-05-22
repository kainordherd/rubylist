class AuditLog < ApplicationRecord
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :auditable, polymorphic: true, optional: true

  validates :action, :occurred_at, presence: true

  def self.record!(action:, actor: nil, auditable: nil, ip: nil, user_agent: nil, metadata: {})
    create!(
      action:,
      actor:,
      auditable:,
      ip:,
      user_agent:,
      metadata:,
      occurred_at: Time.current
    )
  end
end
