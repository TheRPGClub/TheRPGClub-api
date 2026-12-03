# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/library_progress_members', type: :request do
  description = 'Behind the `library_progress` Feature. The community side of Library Progress: the club meter, ' \
                'the members leaderboard (current members with a Game Completion or Playtime counted here, by ' \
                'games completed, then Playtime) and the wall of who completed each game. Upcoming games and ' \
                'Add-ons are left out. Each `user` carries their avatar (`discord_avatar` hash and the stored ' \
                '`avatar_url` path). Not paginated. `genre_id` or `theme_id` (one at most) narrows the club meter, ' \
                'the leaderboard and the wall to the counted games carrying that genre or theme: members are ' \
                're-ranked by their meter over those games, and only those with a Game Completion or Playtime ' \
                'counted on them are listed. A genre or theme none of the games carries answers an empty ' \
                'community, not a 404.'

  filters = lambda do |context|
    context.parameter name: :genre_id, in: :query, required: false, schema: { type: :integer, minimum: 1 },
      description: 'Narrow to the games of this GamedbGenre. Not with `theme_id`.'
    context.parameter name: :theme_id, in: :query, required: false, schema: { type: :integer, minimum: 1 },
      description: 'Narrow to the games of this GamedbTheme. Not with `genre_id`.'
  end

  filtered_example = {
    data: {
      club: { done: 1, total: 2 },
      members: [
        { user: { user_id: '200000000000000001', username: 'sol', global_name: 'Sol', discord_avatar: nil,
                  is_bot: false, role_admin: false, role_moderator: false, role_regular: true, role_dev: false,
                  role_member: true, role_newcomer: false, server_left_at: nil,
                  avatar_url: '/api/v1/users/200000000000000001/avatar' },
          meter: { done: 1, total: 2, playtime_minutes: 900 } }
      ],
      games: [
        { game_id: 17, title: 'Rogue Galaxy', cover_url: nil, date: '2005-12-08', date_precision: 'day',
          completed_by: [] },
        { game_id: 41, title: 'Persona 4', cover_url: nil, date: '2008-07-10', date_precision: 'day',
          completed_by: [ '200000000000000001' ] }
      ]
    }
  }

  path '/api/v1/platforms/{id}/progress/members' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbPlatform id.'

    get "A Platform's Library Progress community" do
      tags 'Library Progress'
      description "#{description} Platform counting is strict: only Game Completions recorded on the Platform, " \
                  'and only Playtime attributable to it (Manual Playtime on it, Provider figures whose platform ' \
                  'resolves to it).'
      produces 'application/json'
      filters.call(self)

      response '200', 'community' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/LibraryCommunity' } }
        example 'application/json', :narrowed_to_a_genre, filtered_example, 'Narrowed to a genre (`genre_id`)'
      end

      response '422', 'both `genre_id` and `theme_id`, or one that is not a positive integer (`invalid_filter`)' do
        schema '$ref' => '#/components/schemas/Error'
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
      filters.call(self)

      response '200', 'community' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/LibraryCommunity' } }
        example 'application/json', :narrowed_to_a_genre, filtered_example, 'Narrowed to a genre (`genre_id`)'
      end

      response '422', 'unknown role (`invalid_role`), or both `genre_id` and `theme_id`, or one that is not a ' \
                      'positive integer (`invalid_filter`)' do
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
