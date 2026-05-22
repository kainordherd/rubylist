module Moderation
  class Decision
    VALID_STATUSES = %w[approved rejected].freeze

    def initialize(record:, moderator:, status:, reason:)
      @record = record
      @moderator = moderator
      @status = status.to_s
      @reason = reason
    end

    def call
      raise ArgumentError, "unsupported moderation decision" unless VALID_STATUSES.include?(status)

      recorded = nil
      ActiveRecord::Base.transaction do
        record.lock!
        if record.pending?
          record.decide!(moderator:, status:, reason:)
          if status == "approved"
            record.email_message.update!(status: :archived, moderation_status: :moderation_approved)
            Email::DistributeMessageJob.perform_async(record.email_message_id)
          else
            record.email_message.update!(status: :rejected, moderation_status: :moderation_rejected)
          end
          AuditLog.record!(
            action: "moderation.#{status}",
            actor: moderator,
            auditable: record.email_message,
            metadata: { moderation_record_id: record.id, reason: }
          )
          recorded = true
        else
          OperationLog.record!(
            component: "moderation",
            severity: :warning,
            message: "duplicate moderation decision ignored",
            metadata: { moderation_record_id: record.id, requested_status: status, moderator_id: moderator.id }
          )
          recorded = false
        end
      end
      recorded
    end

    private

    attr_reader :record, :moderator, :status, :reason
  end
end
