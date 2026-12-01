# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/service_status', type: :request do
  path '/api/v1/service_status' do
    get 'The service status' do
      tags 'Service Status'
      description "When the bot was last active, and until when it may be busy. `last_seen_at` is its last " \
                  'poll for bot jobs (whether or not jobs came back) or its last job report (done or failed); ' \
                  'the bot polls every few seconds while idle. `busy_until` is the latest lease expiry of the ' \
                  'last batch a poll handed it: the bot works a batch to the end before it polls again, so it ' \
                  'can be quiet that long while busy. It stays set when later polls claim nothing. The About ' \
                  'page derives the Bot status from both. Read from a machine-local file, never Postgres or ' \
                  'Solid Cache, so a steady poll lets the database sleep: it needs no authentication. Both are ' \
                  'kept only since the API last started: `last_seen_at` is null until the bot is next active, ' \
                  '`busy_until` until a poll next hands it jobs. ' \
                  "The API's own up/down state is the `/up` health check. " \
                  'Answered with `Cache-Control: no-store`.'
      produces 'application/json'
      security []

      response '200', 'the service status' do
        schema type: :object, properties: {
          data: {
            type: :object,
            properties: {
              bot: {
                type: :object,
                properties: {
                  last_seen_at: { type: :string, format: 'date-time', nullable: true, example: '2026-12-01T20:37:39Z' },
                  busy_until: { type: :string, format: 'date-time', nullable: true, example: '2026-12-01T21:07:30Z' }
                },
                required: %w[last_seen_at busy_until]
              }
            },
            required: %w[bot]
          }
        }, required: %w[data]
      end
    end
  end
end
