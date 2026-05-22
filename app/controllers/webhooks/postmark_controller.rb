module Webhooks
  class PostmarkController < ActionController::Base
    skip_forgery_protection

    before_action :verify_postmark!

    def create
      event = record_event
      Email::WebhookEventEnqueuer.new(event).call if event.queued?
      head :ok
    end

    private

    def verify_postmark!
      Email::PostmarkWebhookVerifier.new(request).verify!
    rescue Email::PostmarkWebhookVerifier::VerificationError
      head :unauthorized
    end

    def record_event
      Email::WebhookRecorder.new(
        provider: "postmark",
        raw_payload: request.raw_post,
        request_metadata:
      ).call
    end

    def request_metadata
      {
        "request_id" => request.request_id,
        "remote_ip" => request.remote_ip,
        "user_agent" => request.user_agent,
        "content_type" => request.content_type,
        "method" => request.method,
        "path" => request.path,
        "headers" => selected_headers
      }.compact
    end

    def selected_headers
      request.headers.env.each_with_object({}) do |(key, value), headers|
        next unless key.start_with?("HTTP_")
        next if key.match?(/AUTHORIZATION|COOKIE/i)

        headers[key] = value.to_s
      end
    end
  end
end
