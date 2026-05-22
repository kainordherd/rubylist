class OperationLog < ApplicationRecord
  enum :severity, { info: 0, warning: 1, error: 2, critical: 3 }

  validates :severity, :component, :message, :occurred_at, presence: true

  def self.record!(component:, message:, severity: :info, metadata: {})
    create!(component:, message:, severity:, metadata:, occurred_at: Time.current)
  end
end
