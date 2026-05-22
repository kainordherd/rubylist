module Auth
  class CleanupExpiredChallengesJob
    include Sidekiq::Job

    sidekiq_options queue: :maintenance, retry: 3

    def perform
      AuthChallenge.expired.where("created_at < ?", 2.days.ago).delete_all
    end
  end
end
