# frozen_string_literal: true

module Api
  module V1
    # Library Progress, the community side (spec api#539, ticket api#543;
    # Libraries::Community): the members leaderboard, the wall of who
    # completed each game, and the club meter. Gated by the
    # `library_progress` Feature; any signed-in member reads it.
    class LibraryProgressMembersController < ApplicationController
      include LibraryLookup

      feature :library_progress

      # GET /api/v1/platforms/:id/progress/members
      # GET /api/v1/companies/:id/progress/members?role=all|developed|published
      #
      # Each member is their UserSummary plus their avatar (Members.summary's
      # `discord_avatar` and `avatar_url`), as on the Franchise members table.
      def show
        library = requested_library
        return if library.nil?

        community = Libraries::Community.new(library).as_json
        members = community[:members].map do |row|
          user = row[:user]
          avatar = Members.summary(user).slice(:discord_avatar, :avatar_url)
          { user: UserSummaryResource.new(user).serializable_hash.merge(avatar), meter: row[:meter] }
        end
        render json: { data: community.merge(members: members).as_json }
      end
    end
  end
end
