module Admin
  class OperationLogsController < ApplicationController
    def index
      @operation_logs = OperationLog
        .order(occurred_at: :desc, id: :desc)
        .limit(200)
    end
  end
end
