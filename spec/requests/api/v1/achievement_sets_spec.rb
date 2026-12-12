# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/achievement_sets', type: :request do
  path '/api/v1/achievement_sets/search' do
    get 'Search unlinked Achievement Sets' do
      tags 'Achievement Sets'
      description "Admin-only (a role_admin member or a dev; the service token is refused). Returns unlinked " \
                  "Achievement Sets whose title contains `q` (case-insensitive), ordered by title, capped at 25, " \
                  'for linking a wild set from the game edit page. A blank `q` returns an empty list.'
      produces 'application/json'

      parameter name: :q, in: :query, schema: { type: :string }, required: false,
                description: 'Title fragment to search for. Blank returns no sets.'

      response '200', 'unlinked sets matching q' do
        schema type: :object, properties: {
          data: { type: :array, items: { '$ref' => '#/components/schemas/AchievementSet' } }
        }
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '403', 'forbidden: caller is not an admin' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/achievement_sets/{id}' do
    parameter name: :id, in: :path, schema: { type: :integer }, required: true,
              description: 'achievement_sets.id.'

    patch "Fix an Achievement Set's GameDB link" do
      tags 'Achievement Sets'
      description "Admin-only (a role_admin member or a dev; the service token is refused). Sets or clears " \
                  "the set's GameDB game. Sets are linked best-effort when created and an existing link is " \
                  'never overwritten automatically, so this is the manual fix.'
      consumes 'application/json'
      produces 'application/json'

      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        properties: {
          data: {
            type: :object,
            properties: {
              game_id: { type: :integer, nullable: true, description: 'gamedb_games.game_id, or null to unlink. Required.' }
            },
            required: %w[game_id]
          }
        },
        required: %w[data]
      }

      response '200', 'link updated' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/AchievementSetLink' } }
      end

      response '400', 'missing game_id' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '403', 'forbidden: caller is not an admin' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '404', 'Achievement Set not found' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '422', 'unknown GameDB game' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end
end
