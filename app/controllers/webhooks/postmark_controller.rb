module Webhooks
  class PostmarkController < ActionController::Base
    skip_forgery_protection

    before_action :verify_postmark!

    def inbound
      event = record_event("inbound")
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :accepted
    end

    def bounce
      event = record_event("bounce")
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :accepted
    end

    def complaint
      event = record_event("complaint")
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :accepted
    end

    def suppression
      event = record_event("suppression")
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :accepted
    end

    def delivery
      event = record_event("delivery")
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :accepted
    end

    private

    def verify_postmark!
      Email::PostmarkWebhookVerifier.new(request).verify!
    rescue Email::PostmarkWebhookVerifier::VerificationError
      head :unauthorized
    end

    def record_event(event_type)
      Email::WebhookRecorder.new(
        provider: "postmark",
        event_type:,
        payload: JSON.parse(request.raw_post),
        headers: request.headers.env.select { |key, _| key.start_with?("HTTP_") }
      ).call
    rescue JSON::ParserError
      OperationLog.record!(component: "postmark_webhook", severity: :warning, message: "invalid JSON webhook body")
      raise ActionController::BadRequest
    end
  end
end
