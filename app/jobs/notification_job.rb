class NotificationJob
  include Sidekiq::Job

  sidekiq_options queue: :notifications, retry: 8

  def perform(kind, record_id, secret = nil)
    case kind
    when "auth_challenge"
      challenge = AuthChallenge.find(record_id)
      return unless challenge.usable?

      AuthMailer.login_challenge(challenge, secret).deliver_now
    when "membership_invitation"
      membership = Membership.find(record_id)
      GroupMailer.membership_invitation(membership).deliver_now
    else
      OperationLog.record!(
        component: "notifications",
        severity: :warning,
        message: "unknown notification kind",
        metadata: { kind:, record_id: }
      )
    end
  end
end
