# frozen_string_literal: true

require "rails_helper"

# The service status (About page, spec api#535): when the bot was last active
# (its last poll for bot jobs or job report) and until when its claimed jobs
# may keep it busy. The About page polls it, so the read must never reach
# Postgres and Neon can sleep while a page sits open.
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

  def bot_status
    get "/api/v1/service_status"
    json.dig("data", "bot")
  end

  def bot_last_seen_at
    bot_status.fetch("last_seen_at")
  end

  def claim_at(time)
    travel_to(time) { post "/api/v1/bot_jobs/claim", headers: service_headers }
    json.fetch("data")
  end

  it "answers anyone with nulls before the bot has checked in" do
    expect(bot_status).to eq("last_seen_at" => nil, "busy_until" => nil)
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to include("no-store")
  end

  it "returns the time of the bot's last poll, whether or not jobs came back" do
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

  it "counts the bot's job reports (done and failed) as check-ins" do
    jobs = Array.new(2) { BotJob.enqueue!(kind: "memberscan", summary: "Scan members") }
    claim_at(Time.utc(2026, 12, 1, 20, 0, 0))

    travel_to(Time.utc(2026, 12, 1, 20, 4, 0)) do
      post "/api/v1/bot_jobs/#{jobs.first.id}/done", headers: service_headers
    end
    expect(bot_last_seen_at).to eq("2026-12-01T20:04:00Z")

    travel_to(Time.utc(2026, 12, 1, 20, 9, 0)) do
      post "/api/v1/bot_jobs/#{jobs.last.id}/failed", params: { data: { error_message: "Discord said no" } },
        headers: service_headers, as: :json
    end
    expect(bot_last_seen_at).to eq("2026-12-01T20:09:00Z")
  end

  it "keeps busy_until at the latest lease of the last claimed batch until another batch is claimed" do
    BotJob.enqueue!(kind: "giveaway_hub_refresh", summary: "Refresh the giveaway hub") # 5 minute lease
    BotJob.enqueue!(kind: "memberscan", summary: "Scan members") # 30 minute lease
    expect(claim_at(Time.utc(2026, 12, 1, 20, 0, 0)).size).to eq(2)
    expect(bot_status["busy_until"]).to eq("2026-12-01T20:30:00Z")

    expect(claim_at(Time.utc(2026, 12, 1, 20, 0, 10))).to eq([])
    expect(bot_status).to eq("last_seen_at" => "2026-12-01T20:00:10Z", "busy_until" => "2026-12-01T20:30:00Z")

    BotJob.enqueue!(kind: "giveaway_hub_refresh", summary: "Refresh the giveaway hub")
    claim_at(Time.utc(2026, 12, 1, 20, 1, 0))
    expect(bot_status["busy_until"]).to eq("2026-12-01T20:06:00Z")
  end

  it "notes the poll before Postgres, so a database failure still shows the bot alive" do
    BotJob.enqueue!(kind: "memberscan", summary: "Scan members")
    allow(BotJob).to receive(:release_expired!).and_raise(ActiveRecord::ConnectionNotEstablished)

    travel_to(Time.utc(2026, 12, 1, 20, 37, 39)) do
      post "/api/v1/bot_jobs/claim", headers: service_headers
    end
    expect(response).to have_http_status(:service_unavailable)
    expect(bot_last_seen_at).to eq("2026-12-01T20:37:39Z")
  end

  it "never fails a claim over a status write" do
    job = BotJob.enqueue!(kind: "memberscan", summary: "Scan members")
    BotJob::WorkSignal.setup!
    # A real SQLite error on every check-in write (a full disk, say).
    db = SQLite3::Database.new(BotJob::WorkSignal.path)
    %w[INSERT UPDATE].each do |event|
      db.execute("CREATE TRIGGER fail_check_in_#{event} BEFORE #{event} ON check_in BEGIN SELECT RAISE(FAIL, 'disk full'); END")
    end
    db.close
    allow(Rails.logger).to receive(:warn).and_call_original

    post "/api/v1/bot_jobs/claim", headers: service_headers

    expect(response).to have_http_status(:ok)
    expect(json.fetch("data").map { |claimed| claimed["id"] }).to eq([ job.id ])
    expect(Rails.logger).to have_received(:warn).with(/bot check-in.*disk full/).at_least(:once)
  end
end
