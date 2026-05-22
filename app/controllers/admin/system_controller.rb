module Admin
  class SystemController < ApplicationController
    require "sidekiq/api"

    def show
      @counts = {
        users: User.count,
        groups: DiscussionGroup.count,
        active_memberships: Membership.active.count,
        archived_messages: EmailMessage.archived.count + EmailMessage.distributed.count,
        pending_moderation: ModerationRecord.pending.count,
        failed_deliveries: DeliveryRecord.failed.count + DeliveryRecord.retry_exhausted.count,
        failed_webhooks: WebhookEvent.failed.count,
        active_suppressions: Suppression.active.count
      }
      @recent_operations = OperationLog.order(occurred_at: :desc).limit(25)
      @recent_failures = DeliveryRecord.where(status: [ :failed, :retry_exhausted ]).order(updated_at: :desc).limit(25)
      @failed_webhooks = WebhookEvent.failed.order(updated_at: :desc).limit(25)
      @service_status = {
        database: database_status,
        redis: redis_status
      }
      @sidekiq_status = sidekiq_status
      @delivery_status_counts = DeliveryRecord.group(:status).count.transform_keys { |key| DeliveryRecord.statuses.key(key) || key }
      @webhook_status_counts = WebhookEvent.group(:status).count.transform_keys { |key| WebhookEvent.statuses.key(key) || key }
    end

    private

    def database_status
      ActiveRecord::Base.connection.execute("SELECT 1")
      "ok"
    rescue StandardError => e
      "#{e.class}: #{e.message}"
    end

    def redis_status
      Sidekiq.redis { |connection| connection.call("PING") }
      "ok"
    rescue StandardError => e
      "#{e.class}: #{e.message}"
    end

    def sidekiq_status
      stats = Sidekiq::Stats.new

      {
        processed: stats.processed,
        failed: stats.failed,
        scheduled: Sidekiq::ScheduledSet.new.size,
        retries: Sidekiq::RetrySet.new.size,
        dead: Sidekiq::DeadSet.new.size,
        processes: Sidekiq::ProcessSet.new.size,
        queues: Sidekiq::Queue.all.sort_by(&:name).map do |queue|
          {
            name: queue.name,
            size: queue.size,
            latency: queue.latency.round(2)
          }
        end
      }
    rescue StandardError => e
      { error: "#{e.class}: #{e.message}" }
    end
  end
end
