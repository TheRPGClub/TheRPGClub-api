# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/library_progress_members', type: :request do
  description = 'Behind the `library_progress` Feature. The community side of Library Progress: the club meter, ' \
                'the members leaderboard (current members with a Game Completion or Playtime counted here, by ' \
                'games completed, then Playtime) and the wall of who completed each game. Upcoming games and ' \
                'Add-ons are left out. Each `user` carries their avatar (`discord_avatar` hash and the stored ' \
                '`avatar_url` path). Not paginated.'

  path '/api/v1/platforms/{id}/progress/members' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbPlatform id.'

    get "A Platform's Library Progress community" do
      tags 'Library Progress'
      description "#{description} Platform counting is strict: only Game Completions recorded on the Platform, " \
                  'and only Playtime attributable to it (Manual Playtime on it, Provider figures whose platform ' \
                  'resolves to it).'
      produces 'application/json'

      response '200', 'community' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/LibraryCommunity' } }
      end

      response '404', 'unknown platform, or the Feature is not open to the caller' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/companies/{id}/progress/members' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbCompany id.'

    get "A Company's Library Progress community" do
      tags 'Library Progress'
      description "#{description} Any Game Completion and all Playtime of a game count, whatever the platform."
      produces 'application/json'
      parameter name: :role, in: :query, required: false,
        schema: { type: :string, enum: %w[all developed published], default: 'developed' },
        description: '`developed` (default), `published`, or `all` (each game once).'

      response '200', 'community' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/LibraryCommunity' } }
      end

      response '422', 'unknown role (`invalid_role`)' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '404', 'unknown company, or the Feature is not open to the caller' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end
end
