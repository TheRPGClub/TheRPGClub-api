# frozen_string_literal: true

module Api
  module V1
    # A Platform's or Company's Library (GLOSSARY.md "Library"; spec api#539).
    # Members only, behind no Feature: it is part of GameDB.
    class LibrariesController < ApplicationController
      include LibraryLookup

      # GET /api/v1/platforms/:id/library
      # GET /api/v1/companies/:id/library?role=all|developed|published
      #
      # The Games view (Libraries::GamesView).
      def show
        library = requested_library
        return if library.nil?

        render json: { data: Libraries::GamesView.new(library).as_json }
      end
    end
  end
end
