# frozen_string_literal: true

module Api
  module V1
    # A Platform's or Company's Library (GLOSSARY.md "Library"; spec api#539),
    # and the /platforms and /companies indexes. Members only, behind no
    # Feature: they are part of GameDB.
    class LibrariesController < ApplicationController
      include LibraryLookup

      BROWSE_PER = 48
      BROWSE_MAX_PER = 120

      # GET /api/v1/platforms/:id/library
      # GET /api/v1/companies/:id/library?role=all|developed|published
      #
      # The Games view (Libraries::GamesView).
      def show
        library = requested_library
        return if library.nil?

        render json: { data: Libraries::GamesView.new(library).as_json }
      end

      # GET /api/v1/platforms/browse?q=&letter=&sort=&page=&per=
      # GET /api/v1/companies/browse?role=&q=&letter=&sort=&page=&per=
      #
      # The index (Libraries::Browse; ticket api#544): every Platform or
      # Company with a game in its Library as a tile, `sort` `az` (default),
      # `games` or `year`, `letter` A to Z or `#`, a Company's `role` as on
      # its page (Developed by default). Each tile gets `progress` (the
      # viewer's `{ done, total }`) when the `library_progress` Feature is
      # open to a signed-in member. Not cached: the read is a fixed handful
      # of queries.
      def browse
        browse = browse_service
        return if browse.nil?

        pagy, holders = pagy(browse.scope, **pagy_options(default_per: BROWSE_PER, max_per: BROWSE_MAX_PER))
        render json: { data: with_progress(browse, browse.rows(holders.to_a)), meta: pagy_meta(pagy) }
      end

      private

      # The Libraries::Browse asked for, or nil after rendering a 422:
      # `invalid_sort`, `invalid_letter` or `invalid_role`.
      def browse_service
        sort = params[:sort].presence || "az"
        unless Libraries::Browse::SORTS.include?(sort)
          return refuse("invalid_sort", "sort must be one of: #{Libraries::Browse::SORTS.join(', ')}")
        end

        letter = params[:letter].presence
        letter = letter.upcase if letter.is_a?(String)
        return refuse("invalid_letter", "letter must be A to Z or #") if letter && !Libraries::Browse::LETTERS.include?(letter)

        options = { q: params[:q], letter: letter, sort: sort }
        return Libraries::Browse.platforms(**options) if params[:library] == "platform"

        role = requested_role
        role && Libraries::Browse.companies(**options, role: role)
      end

      def refuse(error, message)
        render json: { error: error, message: message }, status: :unprocessable_content
        nil
      end

      def with_progress(browse, rows)
        user_id = requester_id
        return rows unless user_id && can_use_feature?(:library_progress)

        progress = browse.progress(rows.pluck(:id), user_id)
        rows.map { |row| row.merge(progress: progress.fetch(row[:id])) }
      end
    end
  end
end
