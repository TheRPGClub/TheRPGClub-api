# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/theme_releases', type: :request do
  staff_rule = 'Signed-in Admins and Superadmins only. Moderators, members and the bot\'s service token get 403.'

  path '/api/v1/theme_releases' do
    get 'List every Theme with its release' do
      tags 'Theme Releases'
      description 'Every Theme in the code list, in list order, with whether it is released, who released it and ' \
                  'when (only the latest release is kept), and how many Members chose it. The club default is ' \
                  'always released. A release whose Theme left the code list is ignored and not listed. Not the ' \
                  "IGDB game themes (`/api/v1/themes`). #{staff_rule}"
      produces 'application/json'

      response '200', 'every Theme' do
        schema type: :object,
          properties: { data: { type: :array, items: { '$ref' => '#/components/schemas/ThemeReleaseEntry' } } },
          required: %w[data]
      end

      response '403', 'forbidden: not a signed-in Admin or Superadmin' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end

  path '/api/v1/theme_releases/{key}' do
    parameter name: :key, in: :path, required: true, schema: { type: :string, enum: Themes.keys },
      description: 'The Theme key.'

    patch 'Release or unrelease a Theme' do
      tags 'Theme Releases'
      description 'Releases (`released: true`) or unreleases a Theme. Releasing records the acting staff member ' \
                  'and the time; unreleasing removes the release and keeps every Member\'s stored choice, which ' \
                  'resolves to the club default until the Theme is released again. Members see the change on ' \
                  'their next request (session and `PUT /api/v1/me/theme`). Setting the release the Theme already ' \
                  'has changes nothing (a re-release keeps who and when) and answers `meta.changed: false`. ' \
                  "Creates no Pending Change and no bot job. #{staff_rule}"
      consumes 'application/json'
      produces 'application/json'

      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        properties: {
          data: {
            type: :object,
            properties: { released: { type: :boolean } },
            required: %w[released]
          }
        },
        required: %w[data]
      }

      response '200', "the Theme's entry after the change" do
        schema type: :object,
          properties: {
            data: { '$ref' => '#/components/schemas/ThemeReleaseEntry' },
            meta: {
              type: :object,
              properties: { changed: { type: :boolean, description: 'False when the Theme already had that release.' } },
              required: %w[changed]
            }
          },
          required: %w[data meta]
      end

      response '400', 'missing `data`' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '403', 'forbidden: not a signed-in Admin or Superadmin' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '404', 'not a Theme in the code list' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '422', '`released` is not a boolean, or unreleasing the club default' do
        schema '$ref' => '#/components/schemas/Error'
      end

      response '401', 'unauthenticated' do
        schema '$ref' => '#/components/schemas/Error'
      end
    end
  end
end
