module Admin
  class AuditLogsController < ApplicationController
    def index
      @audit_logs = AuditLog
        .includes(:actor)
        .order(occurred_at: :desc, id: :desc)
        .limit(200)
    end
  end
end
