class DeliveryRecord < ApplicationRecord
  MAX_ATTEMPTS = 5
  STALE_DELIVERY_AFTER = 30.minutes

  enum :status, {
    queued: 0,
    submitted: 1,
    delivered: 2,
    bounced: 3,
    complained: 4,
    suppressed: 5,
    failed: 6,
    retry_exhausted: 7,
    delivering: 8
  }

  belongs_to :email_message
  belongs_to :discussion_group
  belongs_to :membership
  belongs_to :user

  validates :recipient_email, :idempotency_key, presence: true
  validates :idempotency_key, uniqueness: true
  validates :recipient_email, format: { with: URI::MailTo::EMAIL_REGEXP }

  scope :unfinished, -> { where(status: [ :queued, :delivering, :submitted, :failed ]) }

  def self.recoverable_for_enqueue
    where(
      "(status IN (?) AND attempts < ?) OR (status = ? AND updated_at < ? AND attempts < ?)",
      [ statuses.fetch("queued"), statuses.fetch("failed") ],
      MAX_ATTEMPTS,
      statuses.fetch("delivering"),
      STALE_DELIVERY_AFTER.ago,
      MAX_ATTEMPTS
    )
  end

  def retryable?
    failed? && attempts < MAX_ATTEMPTS
  end

  def claim_for_delivery!
    with_lock do
      reload
      next false unless claimable_for_delivery?

      update!(
        status: :delivering,
        attempts: attempts + 1,
        failed_at: nil,
        next_attempt_at: nil,
        last_error: nil,
        metadata: metadata.merge("delivery_attempt_started_at" => Time.current.iso8601)
      )
      true
    end
  end

  def recoverable_for_enqueue?
    return false if attempts >= MAX_ATTEMPTS

    queued? || failed? || stale_delivery_attempt?
  end

  def mark_submitted!(postmark_message_id:, response_metadata:)
    attributes = {
      status: :submitted,
      submitted_at: Time.current,
      metadata: metadata.merge("postmark_response" => response_metadata)
    }
    attributes[:postmark_message_id] = postmark_message_id if postmark_message_id.present?
    update!(attributes)
  end

  def mark_failed!(error)
    status_value = attempts >= MAX_ATTEMPTS ? :retry_exhausted : :failed
    update!(status: status_value, failed_at: Time.current, last_error: error.to_s)
  end

  def requeue!(reset_attempts: false)
    attributes = {
      status: :queued,
      failed_at: nil,
      next_attempt_at: nil,
      last_error: nil,
      metadata: metadata.except("delivery_job_enqueued_at")
    }
    attributes[:attempts] = 0 if reset_attempts
    update!(attributes)
  end

  private

  def claimable_for_delivery?
    return false if submitted? || delivered? || bounced? || complained? || suppressed? || retry_exhausted?
    return false if failed? && attempts >= MAX_ATTEMPTS
    return false if delivering? && !stale_delivery_attempt?

    queued? || failed? || delivering?
  end

  def stale_delivery_attempt?
    delivering? && updated_at < STALE_DELIVERY_AFTER.ago
  end
end
