module Email
  class CleanupOldWebhookEventsJob
    include Sidekiq::Job

    sidekiq_options queue: :maintenance, retry: 3

    def perform
      WebhookEvent.processed.where("created_at < ?", 90.days.ago).delete_all
    end
  end
end
