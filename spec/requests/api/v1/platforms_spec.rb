# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/platforms', type: :request do
  path '/api/v1/platforms' do
    get 'List platforms' do
      tags 'Platforms'
      description 'Returns gaming platforms (consoles, PC, mobile, etc.). Supports `q` for case-insensitive name/code search, ' \
                  'exact `code` lookup, and IGDB-id filtering via `igdb_ids[]` / `igdb_id`. All filters return the paginated ' \
                  'list shape (a single matching platform comes back as a one-element list).'
      produces 'application/json'
      parameter name: :q, in: :query, schema: { type: :string }, required: false, description: 'Search term against `platform_name` or `platform_code`.'
      parameter name: :code, in: :query, schema: { type: :string }, required: false,
        description: 'Exact `platform_code` lookup (e.g. `PS5`, `SWITCH`).'
      parameter name: 'igdb_ids[]', in: :query, required: false, explode: true, style: :form,
        schema: { type: :array, items: { type: :integer } },
        description: 'Filter to platforms with any of these `igdb_platform_id`s. Repeat the param: `igdb_ids[]=6&igdb_ids[]=48`.'
      parameter name: :igdb_id, in: :query, schema: { type: :integer }, required: false,
        description: 'Single-id convenience form of `igdb_ids[]` (filters on `igdb_platform_id`).'
      parameter name: :with_games, in: :query, schema: { type: :boolean }, required: false,
        description: 'Only the platforms at least one GameDB game is on.'
      parameter name: :page, in: :query, schema: { type: :integer, default: 1, minimum: 1 }, required: false
      parameter name: :per, in: :query, schema: { type: :integer, default: 50, maximum: 500 }, required: false
      parameter name: :limit, in: :query, schema: { type: :integer, maximum: 500 }, required: false,
        description: 'Deprecated alias for `per` (transitional, for the unaudited Discord bot).'
      parameter name: :offset, in: :query, schema: { type: :integer, minimum: 0 }, required: false,
        description: 'Deprecated; converted to a page number (transitional, for the unaudited Discord bot).'

      response '200', 'platforms list' do
        schema type: :object, properties: {
          data: { type: :array, items: { '$ref' => '#/components/schemas/Platform' } },
          meta: { '$ref' => '#/components/schemas/PaginationMeta' }
        }
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end

    post 'Create or upsert a platform' do
      tags 'Platforms'
      description 'Admin/service-only find-or-create keyed on `igdb_platform_id` (the bot\'s `ensurePlatform`). ' \
                  'The payload fields map onto the columns: `code` -> platform_code, `name` -> platform_name, ' \
                  '`igdb_id` -> igdb_platform_id. Returns the existing platform with 200 when the IGDB id is ' \
                  'already known, or creates it and returns 201. `code`/`name` are applied only on create.'
      consumes 'application/json'
      produces 'application/json'

      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        properties: {
          data: {
            type: :object,
            properties: {
              code: { type: :string, description: 'Internal platform code, e.g. `PS5` (set only on create).' },
              name: { type: :string, description: 'Platform name (set only on create).' },
              igdb_id: { type: :integer, description: 'IGDB platform id. Required; the upsert key.' }
            },
            required: %w[igdb_id]
          }
        },
        required: %w[data]
      }

      response '201', 'platform created' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/Platform' } }
      end

      response '200', 'existing platform (matched on IGDB id)' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/Platform' } }
      end

      response '403', 'forbidden — caller is not an admin or service' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '422', 'validation failed (missing `igdb_id` or blank `code`/`name`)' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/platforms/browse' do
    get 'Browse platforms (the /platforms index)' do
      tags 'Platforms'
      description 'Every Platform with at least one GameDB game other than an Add-on in its Library (GLOSSARY.md ' \
                  '"Library"; an Upcoming one is enough), as the /platforms index shows it: its games counted as on ' \
                  'its page (out already, Add-ons aside), Upcoming games and Add-ons apart, the counted games\' ' \
                  'first and latest years, and up to eight covers (those the most current members completed on ' \
                  'the Platform first, then newest). Each tile has `progress` (the viewer\'s games completed on that Platform, strictly, of ' \
                  'the total) only when the `library_progress` Feature is open to the signed-in member. Members ' \
                  'only, behind no Feature.'
      produces 'application/json'
      parameter name: :q, in: :query, schema: { type: :string }, required: false,
        description: 'Case-insensitive search against the name and the abbreviation.'
      parameter name: :letter, in: :query, schema: { type: :string, enum: [ *'A'..'Z', '#' ] }, required: false,
        description: 'Names starting with this letter (any case, accents ignored), or `#` for names that ' \
                     'don\'t start with one. Anything else, a list included, is 422 `invalid_letter`.'
      parameter name: :sort, in: :query, schema: { type: :string, enum: %w[az games year], default: 'az' },
        required: false, description: '`az` by name, `games` most counted games first, `year` by first year, ' \
                                      'earliest first (a Library with only Upcoming games last).'
      parameter name: :page, in: :query, schema: { type: :integer, default: 1, minimum: 1 }, required: false
      parameter name: :per, in: :query, schema: { type: :integer, default: 48, maximum: 120 }, required: false

      response '200', 'platform tiles' do
        schema type: :object, properties: {
          data: { type: :array, items: { '$ref' => '#/components/schemas/LibraryTile' } },
          meta: { '$ref' => '#/components/schemas/PaginationMeta' }
        }
      end

      response '422', 'an unknown `sort` (`invalid_sort`) or `letter` (`invalid_letter`)' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/platforms/{id}' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbPlatform id.'

    get 'Show platform' do
      tags 'Platforms'
      description 'Returns the full platform record (all columns, including the IGDB ' \
                  'bookkeeping fields the list response trims).'
      produces 'application/json'

      response '200', 'platform' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/PlatformDetail' } }
      end

      response '404', 'platform not found' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/platforms/{id}/library' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbPlatform id.'

    get "A Platform's Library" do
      tags 'Platforms'
      description 'The Games view of the Platform\'s Library (GLOSSARY.md "Library"): every GameDB game linked to ' \
                  'the Platform or with a Release on it, in date order, then the Upcoming games. A game\'s date is ' \
                  'its earliest Release on the Platform across regions, or with no Release there its first release ' \
                  'date anywhere; earliest by the end of each Release\'s period, so a vague Release never beats a ' \
                  'precise one inside its period. TBA and future games are Upcoming; Add-ons sit under their parent. Members only, ' \
                  'behind no Feature.'
      produces 'application/json'

      response '200', 'library' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/Library' } }
      end

      response '404', 'platform not found' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/platforms/{id}/progress' do
    parameter name: :id, in: :path, schema: { type: :string }, required: true, description: 'GamedbPlatform id.'

    get "A member's Library Progress on a Platform" do
      tags 'Library Progress'
      description 'Behind the `library_progress` Feature. The member\'s Library meter, a meter per genre and per ' \
                  'theme of the Library\'s games, and each game with its mark. Counting is strict: a game is ' \
                  'completed only when a Game Completion of it records this Platform, and hours are only Playtime ' \
                  'on it (Manual Playtime entries on it, Provider figures whose platform resolves to it). ' \
                  '`without_platform` counts the member\'s Completions of these games with no platform recorded, ' \
                  'and `completed_elsewhere` names the other Platforms a game not completed here was completed ' \
                  'on. Upcoming games and Add-ons are left out. Any signed-in member reads anyone\'s.'
      produces 'application/json'
      parameter name: :user_id, in: :query, schema: { type: :string }, required: false,
        description: 'The member; defaults to the signed-in member. The bot must give it.'

      response '200', 'progress' do
        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/LibraryProgress' } }
      end

      response '400', 'the bot gave no `user_id`, or more than one was given (`invalid_user_id`)' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '404', 'unknown platform or member, or the Feature is not open to the caller' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end
end
