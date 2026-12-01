# frozen_string_literal: true

module Api
  module V1
    # The service status the About page polls (spec api#535): when the bot
    # was last active (its last poll for bot jobs or job report) and until
    # when the batch it last claimed may keep it busy. Answers anyone, unchecked, from
    # the machine-local SQLite file beside BotJob::WorkSignal, so the poll
    # never reaches Postgres or Solid Cache (a session read would) and Neon
    # can sleep. The API's own up/down state is Rails' /up health check.
    class ServiceStatusController < ApplicationController
      skip_before_action :require_authentication!

      # GET /api/v1/service_status
      def show
        response.headers["Cache-Control"] = "no-store"
        check_in = BotJob::WorkSignal.check_in
        render json: { data: { bot: check_in.transform_values { |time| time&.utc&.iso8601 } } }
      end
    end
  end
end
