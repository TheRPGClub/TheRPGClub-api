# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'api/v1/service_status', type: :request do
  path '/api/v1/service_status' do
    get 'The service status' do
      tags 'Service Status'
      description "When the bot last checked in: the time of its last bot job claim (its poll, about every 10 " \
                  'seconds, whether or not jobs came back). The About page derives the Bot status from it. ' \
                  'Read from a machine-local file, never Postgres or Solid Cache, so a steady poll lets the ' \
                  'database sleep: it needs no authentication. `last_seen_at` is null until the bot has ' \
                  "checked in on this API machine (a fresh machine reads as not checked yet). The API's own " \
                  'up/down state is the `/up` health check. Answered with `Cache-Control: no-store`.'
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
                  last_seen_at: { type: :string, format: 'date-time', nullable: true, example: '2026-12-01T20:37:39Z' }
                },
                required: %w[last_seen_at]
              }
            },
            required: %w[bot]
          }
        }, required: %w[data]
      end
    end
  end
end
