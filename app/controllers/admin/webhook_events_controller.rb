module Admin
  class WebhookEventsController < ApplicationController
    def index
      @status = params[:status].to_s
      @webhook_events = WebhookEvent.order(received_at: :desc, id: :desc)
      @webhook_events = @webhook_events.where(status: WebhookEvent.statuses.fetch(@status)) if WebhookEvent.statuses.key?(@status)
      @webhook_events = @webhook_events.limit(200)
    end

    def replay
      event = WebhookEvent.find(params[:id])
      event.requeue!
      Email::WebhookEventEnqueuer.new(event).call
      audit!("webhook_event.replay", auditable: event, metadata: { event_type: event.event_type })
      redirect_back fallback_location: admin_webhook_events_path, notice: "Webhook replay queued."
    end
  end
end
