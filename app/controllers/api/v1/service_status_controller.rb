# frozen_string_literal: true

module Api
  module V1
    # The service status the About page polls (spec api#535): when the bot
    # last checked in by polling for bot jobs. Answers anyone, unchecked, from
    # the machine-local SQLite file beside BotJob::WorkSignal, so the poll
    # never reaches Postgres or Solid Cache (a session read would) and Neon
    # can sleep. The API's own up/down state is Rails' /up health check.
    class ServiceStatusController < ApplicationController
      skip_before_action :require_authentication!

      # GET /api/v1/service_status
      def show
        response.headers["Cache-Control"] = "no-store"
        render json: { data: { bot: { last_seen_at: BotJob::WorkSignal.last_check_in_at&.utc&.iso8601 } } }
      end
    end
  end
end
