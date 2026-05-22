class EmailAttachment < ApplicationRecord
  enum :status, { accepted: 0, rejected: 1, quarantined: 2 }

  belongs_to :email_message, counter_cache: :attachments_count

  validates :filename, :content_type, :byte_size, :checksum, :storage_key, presence: true
  validates :byte_size, numericality: { greater_than_or_equal_to: 0 }
  validates :storage_key, format: { with: %r{\A[0-9]+/[0-9a-f-]{36}-[a-z0-9-]+\z} }

  def storage_path
    storage_root.join(storage_key)
  end

  def safe_storage_path
    path = storage_path.expand_path
    root = storage_root.expand_path
    raise ActiveRecord::RecordNotFound unless path.to_s.start_with?("#{root}/")

    path
  end

  def safe_filename
    File.basename(filename.to_s).presence || "attachment"
  end

  private

  def storage_root
    Rails.root.join(ENV.fetch("EMAIL_ATTACHMENT_STORAGE_ROOT", "storage/email_attachments"))
  end
end
