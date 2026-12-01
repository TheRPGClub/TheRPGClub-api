# frozen_string_literal: true

module Api
  module V1
    # GET /api/v1/theme_releases and PATCH /api/v1/theme_releases/:key
    #
    # Staff release Themes (spec api#530, ticket api#531; docs/adr/0018):
    # Admins and Superadmins see every Theme in the code list with its
    # release and how many Members chose it, and release or unrelease one.
    # Shaped like Feature Flags (FeaturesController). Named ThemeReleases
    # because ThemesController serves GameDB's IGDB themes.
    #
    # Signed-in staff only: the bot never draws Themes, so the service token
    # is refused. A release reaches Members on their next request; it makes
    # no Pending Change and queues no bot job.
    #
    # Not behind the feature gate: the staff desk is not part of any Feature.
    class ThemeReleasesController < ApplicationController
      before_action :require_signed_in_staff!

      # GET /api/v1/theme_releases
      def index
        render json: { data: Themes::StaffList.new.entries }
      end

      # PATCH /api/v1/theme_releases/:key
      # Body: { "data": { "released": true | false } }
      # 404 for a key not in the code list; 422 for a `released` that is not a
      # boolean, or for unreleasing the club default. Neither changes anything.
      def update
        return render(json: { error: "not_found" }, status: :not_found) unless Themes.known?(params[:key])

        data = request_data

        released = data["released"]
        unless [ true, false ].include?(released)
          return render(json: { error: "released must be true or false" }, status: :unprocessable_content)
        end

        changed = Themes.release!(params[:key], released, by: current_principal.discord_id)
        render json: { data: Themes::StaffList.new.entry_for(params[:key]), meta: { changed: changed } }
      rescue Themes::Invalid => error
        render json: { error: error.message }, status: :unprocessable_content
      end

      private

      def require_signed_in_staff!
        gate_or_forbid(current_principal.discord_user? && admin_or_above?)
      end
    end
  end
end
