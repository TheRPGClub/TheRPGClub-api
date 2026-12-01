# frozen_string_literal: true

require "rails_helper"

# The service status (About page, spec api#535): when the bot last checked in
# by polling for bot jobs. The About page polls it, so the read must never
# reach Postgres and Neon can sleep while a page sits open.
RSpec.describe "api/v1/service_status behavior", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  # Each example starts as a fresh machine: no signal file.
  before { FileUtils.rm_f(BotJob::WorkSignal.path) }

  # Postgres statements the block runs (the check-in is raw SQLite, so it
  # never shows up here).
  def postgres_queries
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
  end

  def bot_last_seen_at
    get "/api/v1/service_status"
    json.dig("data", "bot", "last_seen_at")
  end

  it "answers anyone with null before the bot has checked in" do
    expect(bot_last_seen_at).to be_nil
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to include("no-store")
  end

  it "returns the time of the bot's last claim, whether or not jobs came back" do
    travel_to Time.utc(2026, 12, 1, 20, 37, 39) do
      post "/api/v1/bot_jobs/claim", headers: service_headers
      expect(json["data"]).to eq([])
    end
    expect(bot_last_seen_at).to eq("2026-12-01T20:37:39Z")

    BotJob.enqueue!(kind: "memberscan", summary: "Scan members")
    travel_to Time.utc(2026, 12, 1, 20, 37, 49) do
      post "/api/v1/bot_jobs/claim", headers: service_headers
      expect(json["data"].size).to eq(1)
    end
    expect(bot_last_seen_at).to eq("2026-12-01T20:37:49Z")
  end

  it "makes no Postgres queries, even with a member's session" do
    post "/api/v1/bot_jobs/claim", headers: service_headers
    headers = auth_headers_for(create(:user, role_member: true))

    queries = postgres_queries { get "/api/v1/service_status", headers: headers }

    expect(response).to have_http_status(:ok)
    expect(json.dig("data", "bot", "last_seen_at")).to be_present
    expect(queries).to be_empty
  end
end
