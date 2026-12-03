# frozen_string_literal: true

module Api
  module V1
    # Library Progress, the community side (spec api#539, ticket api#543;
    # Libraries::Community): the members leaderboard, the wall of who
    # completed each game, and the club meter. Gated by the
    # `library_progress` Feature; any signed-in member reads it.
    class LibraryProgressMembersController < ApplicationController
      feature :library_progress

      include LibraryLookup

      # The query parameters that narrow the community to a genre or theme.
      FILTERS = %i[genre_id theme_id].freeze

      # GET /api/v1/platforms/:id/progress/members
      # GET /api/v1/companies/:id/progress/members?role=all|developed|published
      #
      # Each member is their UserSummary plus their avatar (Members.summary's
      # `discord_avatar` and `avatar_url`), as on the Franchise members table.
      #
      # Either path takes `genre_id` or `theme_id` (a positive integer, one at
      # most), the Library Progress tab's genre/theme picker (spec api#539):
      # the club meter, the leaderboard and the wall narrow to the counted
      # games carrying that genre or theme. Both, or a value that isn't a
      # positive integer, answer 422 `invalid_filter`; an unknown Library's
      # 404 (and a bad role's 422) comes first.
      def show
        library = requested_library
        return if library.nil?

        filter = requested_filter
        return if filter.nil?

        community = Libraries::Community.new(library, **filter).as_json
        members = community[:members].map do |row|
          user = row[:user]
          avatar = Members.summary(user).slice(:discord_avatar, :avatar_url)
          { user: UserSummaryResource.new(user).serializable_hash.merge(avatar), meter: row[:meter] }
        end
        render json: { data: community.merge(members: members).as_json }
      end

      private

      # `{}`, `{ genre_id: }` or `{ theme_id: }`; nil after rendering the 422.
      # A blank value counts as not given, as a blank `role` does.
      def requested_filter
        given = FILTERS.select { |key| params[key].present? }
        return {} if given.empty?
        return invalid_filter("send genre_id or theme_id, not both") if given.size > 1

        key = given.first
        value = params[key]
        return invalid_filter("#{key} must be a positive integer") unless value.is_a?(String) && value.match?(/\A[1-9]\d{0,17}\z/)

        { key => value.to_i }
      end

      def invalid_filter(message)
        render json: { error: "invalid_filter", message: message }, status: :unprocessable_content
        nil
      end
    end
  end
end
