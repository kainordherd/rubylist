namespace :rubylist do
  namespace :maintenance do
    desc "Enqueue expired authentication challenge cleanup"
    task cleanup_auth_challenges: :environment do
      Auth::CleanupExpiredChallengesJob.perform_async
      puts "enqueued Auth::CleanupExpiredChallengesJob"
    end

    desc "Enqueue old webhook event cleanup"
    task cleanup_webhook_events: :environment do
      Email::CleanupOldWebhookEventsJob.perform_async
      puts "enqueued Email::CleanupOldWebhookEventsJob"
    end

    desc "Enqueue delivery queue recovery from durable delivery records"
    task recover_delivery_queue: :environment do
      Email::RecoverDeliveryQueueJob.perform_async
      puts "enqueued Email::RecoverDeliveryQueueJob"
    end

    desc "Enqueue failed or stale webhook event replay"
    task replay_webhook_events: :environment do
      Email::ReplayWebhookEventsJob.perform_async
      puts "enqueued Email::ReplayWebhookEventsJob"
    end

    desc "Enqueue routine cleanup jobs"
    task enqueue: [ :cleanup_auth_challenges, :cleanup_webhook_events ] do
      puts "enqueued rubylist maintenance jobs"
    end

    desc "Enqueue recovery jobs after Sidekiq or Redis loss"
    task recover: [ :recover_delivery_queue, :replay_webhook_events ] do
      puts "enqueued rubylist recovery jobs"
    end

    desc "Print operational backlog counts"
    task status: :environment do
      puts "failed_delivery_records=#{DeliveryRecord.failed.count + DeliveryRecord.retry_exhausted.count}"
      puts "recoverable_delivery_records=#{DeliveryRecord.recoverable_for_enqueue.count}"
      puts "pending_moderation_records=#{ModerationRecord.pending.count}"
      puts "failed_webhook_events=#{WebhookEvent.failed.count}"
      puts "recoverable_webhook_events=#{WebhookEvent.recoverable_for_enqueue.count}"
      puts "active_suppressions=#{Suppression.active.count}"
    end
  end
end
