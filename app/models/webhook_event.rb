class WebhookEvent < ApplicationRecord
  STALE_PROCESSING_AFTER = 30.minutes

  enum :status, { queued: 0, processing: 1, processed: 2, failed: 3, ignored: 4 }

  validates :provider, :event_type, :event_key, :payload_digest, :received_at, presence: true
  validates :event_key, uniqueness: { scope: [ :provider, :event_type ] }

  def self.recoverable_for_enqueue
    where(
      "status IN (?) OR (status = ? AND updated_at < ?)",
      [ statuses.fetch("queued"), statuses.fetch("failed") ],
      statuses.fetch("processing"),
      STALE_PROCESSING_AFTER.ago
    )
  end

  def process!
    should_process = with_lock do
      if processed? || processing_recently_started?
        false
      else
        update!(status: :processing, processing_attempts: processing_attempts + 1)
        true
      end
    end
    return unless should_process

    yield
    update!(status: :processed, processed_at: Time.current, last_error: nil)
  rescue StandardError => e
    update!(status: :failed, last_error: "#{e.class}: #{e.message}")
    raise
  end

  def recoverable_for_enqueue?
    queued? || failed? || stale_processing?
  end

  def requeue!
    update!(status: :queued, processed_at: nil, last_error: nil)
  end

  def merge_metadata!(values)
    update!(metadata: metadata.deep_merge(values.deep_stringify_keys))
  end

  def merge_related_records!(values)
    update!(related_records: related_records.deep_merge(values.deep_stringify_keys))
  end

  private

  def stale_processing?
    processing? && updated_at < STALE_PROCESSING_AFTER.ago
  end

  def processing_recently_started?
    processing? && !stale_processing?
  end
end
