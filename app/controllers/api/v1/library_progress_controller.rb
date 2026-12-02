# frozen_string_literal: true

module Api
  module V1
    # Library Progress (spec api#539): progress on a Platform's or Company's
    # Library. Gated by the `library_progress` Feature. Any signed-in member
    # reads anyone's progress.
    class LibraryProgressController < ApplicationController
      feature :library_progress

      include LibraryLookup

      # GET /api/v1/platforms/:id/progress?user_id=
      # GET /api/v1/companies/:id/progress?role=&user_id=
      #
      # A member's meters (Libraries::Meters; ticket api#542). `user_id`
      # defaults to the signed-in member; the bot must name one (400), and
      # more than one is 400 `invalid_user_id`. 404 for an unknown member,
      # Platform or Company; 422 `invalid_role`.
      def show
        user_id = params[:user_id].presence || requester_id
        raise ActionController::ParameterMissing, :user_id if user_id.nil?
        return render_invalid_user_id unless user_id.is_a?(String)

        user = RpgClubUser.find(user_id)
        library = requested_library
        return if library.nil?

        render json: { data: Libraries::Meters.new(library).for(user.user_id).as_json }
      end

      private

      def render_invalid_user_id
        render json: { error: "invalid_user_id", message: "user_id must be one member id" }, status: :bad_request
      end
    end
  end
end
