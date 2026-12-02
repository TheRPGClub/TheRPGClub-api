# frozen_string_literal: true

require "rails_helper"

# Library Progress, a member's meters (spec api#539, ticket api#542;
# GLOSSARY.md "Library", "Game Completion", "Playtime"): the Library meter,
# a meter per genre and per theme, each game's mark, and on a Platform the
# Completions with no platform recorded. Platform pages count strictly;
# Company pages count any Completion and all Playtime. Gated by the
# `library_progress` Feature.
RSpec.describe "Library Progress meters", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:member) { create(:user) }
  let(:ps2) { create(:platform, platform_name: "PlayStation 2", platform_abbreviation: "PS2") }
  let(:ps5) { create(:platform, platform_name: "PlayStation 5", platform_abbreviation: "PS5") }
  let(:okami) { create(:game, title: "Okami", initial_release_date: Time.utc(2006, 4, 20)) }
  let(:shadow) { create(:game, title: "Shadow of the Colossus", initial_release_date: Time.utc(2005, 10, 18)) }

  def meter(done, total, minutes, played: 0)
    { "done" => done, "played" => played, "total" => total, "playtime_minutes" => minutes }
  end

  def on(platform, *games) = games.each { |game| create(:game_platform, game: game, platform: platform) }

  def complete(game, on: nil, user: member, type: "Main Story")
    create(:completion, user: user, game: game, platform_id: on&.platform_id, completion_type: type)
  end

  def manual(game, minutes, on: nil, user: member)
    create(:manual_playtime, user: user, game: game, platform: on, minutes: minutes)
  end

  def progress(platform = ps2, user_id: nil, as: member)
    get "/api/v1/platforms/#{platform.platform_id}/progress", params: { user_id: user_id }.compact,
      headers: auth_headers_for(as)
    expect(response).to have_http_status(:ok)
    json.fetch("data")
  end

  def game_row(data, game) = data.fetch("games").find { |row| row["game_id"] == game.game_id }

  describe "GET /platforms/:id/progress" do
    before { on(ps2, okami, shadow) }

    it "counts only Game Completions and Playtime recorded on the Platform" do
      complete(okami, on: ps2, type: "Completionist")
      complete(shadow, on: ps5)
      manual(okami, 600, on: ps2)
      manual(okami, 900, on: ps5)
      manual(shadow, 300)

      data = progress

      expect(data).to include("user_id" => member.user_id, "kind" => "platform", "id" => ps2.platform_id,
        "role" => nil)
      expect(data.dig("meters", "library")).to eq(meter(1, 2, 600))
      expect(game_row(data, okami)).to include("done" => true, "completion_type" => "Completionist",
        "playtime_minutes" => 600, "completed_elsewhere" => [])
      expect(game_row(data, shadow)).to include("done" => false, "completion_type" => nil, "playtime_minutes" => 0)
    end

    it "counts the games played here but not completed here in every meter" do
      ico = create(:game, title: "Ico", initial_release_date: Time.utc(2001, 9, 24))
      on(ps2, ico)
      adventure = create(:genre, name: "Adventure")
      fantasy = create(:theme, name: "Fantasy")
      [ okami, shadow, ico ].each { |game| create(:game_genre, game: game, genre: adventure) }
      GamedbGameTheme.create!(game: shadow, theme: fantasy)
      complete(okami, on: ps2)
      manual(okami, 60, on: ps2)
      complete(shadow, on: ps5)
      manual(shadow, 300, on: ps2)
      manual(ico, 90, on: ps5)

      meters = progress.fetch("meters")

      expect(meters.fetch("library")).to eq(meter(1, 3, 360, played: 1))
      expect(meters.fetch("genres").sole).to include(meter(1, 3, 360, played: 1))
      expect(meters.fetch("themes").sole).to include(meter(0, 1, 300, played: 1))
    end

    it "counts the member's Completions here with no platform recorded, each one" do
      complete(okami)
      complete(okami, type: "Completionist")
      complete(shadow, on: ps2)
      complete(shadow, user: create(:user))

      data = progress

      expect(data).to include("without_platform" => 2)
      expect(data.dig("meters", "library")).to eq(meter(1, 2, 0))
      expect(game_row(data, okami)).to include("done" => false, "completed_elsewhere" => [])
    end

    it "marks a game the member completed on other Platforms, without counting it" do
      switch = create(:platform, platform_name: "Nintendo Switch", platform_abbreviation: nil)
      complete(okami, on: ps5)
      complete(okami, on: switch)
      complete(shadow, on: ps2)
      complete(shadow, on: ps5)

      data = progress

      expect(data.dig("meters", "library")).to eq(meter(1, 2, 0))
      expect(game_row(data, okami).fetch("completed_elsewhere")).to contain_exactly(
        { "platform_id" => ps5.platform_id, "name" => "PlayStation 5", "abbreviation" => "PS5" },
        { "platform_id" => switch.platform_id, "name" => "Nintendo Switch", "abbreviation" => nil }
      )
      expect(game_row(data, shadow).fetch("completed_elsewhere")).to eq([])
    end

    it "gives a meter per genre and per theme present, a game counting in each of its own, biggest first" do
      ico = create(:game, title: "Ico", initial_release_date: Time.utc(2001, 9, 24))
      on(ps2, ico)
      adventure = create(:genre, name: "Adventure")
      rpg = create(:genre, name: "Role-playing (RPG)")
      create(:genre, name: "Racing")
      fantasy = create(:theme, name: "Fantasy")
      action = create(:theme, name: "Action")
      [ okami, shadow, ico ].each { |game| create(:game_genre, game: game, genre: adventure) }
      create(:game_genre, game: okami, genre: rpg)
      GamedbGameTheme.create!(game: okami, theme: fantasy)
      GamedbGameTheme.create!(game: okami, theme: action)
      GamedbGameTheme.create!(game: shadow, theme: fantasy)
      complete(okami, on: ps2)
      manual(okami, 120, on: ps2)
      manual(ico, 60, on: ps2)

      meters = progress.fetch("meters")

      expect(meters.fetch("library")).to eq(meter(1, 3, 180, played: 1))
      expect(meters.fetch("genres")).to eq([
        { "genre_id" => adventure.genre_id, "name" => "Adventure", **meter(1, 3, 180, played: 1) },
        { "genre_id" => rpg.genre_id, "name" => "Role-playing (RPG)", **meter(1, 1, 120) }
      ])
      expect(meters.fetch("themes")).to eq([
        { "theme_id" => fantasy.theme_id, "name" => "Fantasy", **meter(1, 2, 120) },
        { "theme_id" => action.theme_id, "name" => "Action", **meter(1, 1, 120) }
      ])
    end

    it "leaves Upcoming games and Add-ons out of every meter and the games" do
      fantasy = create(:theme, name: "Fantasy")
      okami.update!(igdb_id: 700_001)
      dlc = create(:game, title: "Okami Extra", parent_igdb_id: 700_001, initial_release_date: Time.utc(2006, 5, 1))
      soon = create(:game, title: "Soon", initial_release_date: Time.utc(2027, 3, 1))
      tba = create(:game, title: "TBA")
      on(ps2, dlc, soon, tba)
      [ soon, tba, dlc ].each do |game|
        GamedbGameTheme.create!(game: game, theme: fantasy)
        complete(game, on: ps2)
        manual(game, 500, on: ps2)
        complete(game)
      end

      data = travel_to(Time.utc(2026, 12, 2, 17)) { progress }

      expect(data.dig("meters", "library")).to eq(meter(0, 2, 0))
      expect(data.dig("meters", "themes")).to eq([])
      expect(data.fetch("games").pluck("game_id")).to eq([ shadow.game_id, okami.game_id ])
      expect(data).to include("without_platform" => 0)
    end

    it "reads an empty Library and a member with nothing done sensibly" do
      empty = create(:platform)

      expect(progress(empty)).to include("meters" => { "library" => meter(0, 0, 0), "genres" => [], "themes" => [] },
        "without_platform" => 0, "games" => [])
      expect(progress.dig("meters", "library")).to eq(meter(0, 2, 0))
    end
  end
  describe "GET /companies/:id/progress" do
    let(:clover) { create(:company, name: "Clover Studio") }
    let(:capcom) { create(:company, name: "Capcom") }
    let(:viewtiful) { create(:game, title: "Viewtiful Joe", initial_release_date: Time.utc(2003, 6, 26)) }

    before do
      GamedbGameCompany.create!(game: okami, company: clover, role: "Developer")
      GamedbGameCompany.create!(game: okami, company: capcom, role: "Publisher")
      GamedbGameCompany.create!(game: viewtiful, company: capcom, role: "Developer")
      GamedbGameCompany.create!(game: viewtiful, company: capcom, role: "Publisher")
      GamedbGameCompany.create!(game: shadow, company: capcom, role: "Developer")
    end

    def company_progress(company, role: nil, as: member)
      get "/api/v1/companies/#{company.company_id}/progress", params: { role: role }.compact,
        headers: auth_headers_for(as)
      expect(response).to have_http_status(:ok)
      json.fetch("data")
    end

    it "counts any Game Completion and all Playtime, with no platform nudge or marks" do
      complete(okami, on: ps5)
      complete(okami)
      manual(okami, 600, on: ps2)
      manual(okami, 120)

      data = company_progress(clover)

      expect(data).to include("kind" => "company", "id" => clover.company_id, "role" => "developed",
        "without_platform" => nil)
      expect(data.dig("meters", "library")).to eq(meter(1, 1, 720))
      expect(game_row(data, okami)).to include("done" => true, "completed_elsewhere" => [])
    end

    it "follows the role switch" do
      complete(okami)
      complete(viewtiful)
      manual(shadow, 60)

      expect(company_progress(capcom).dig("meters", "library")).to eq(meter(1, 2, 60, played: 1))
      expect(company_progress(capcom, role: "published").dig("meters", "library")).to eq(meter(2, 2, 0))
      all = company_progress(capcom, role: "all")
      expect(all).to include("role" => "all")
      expect(all.dig("meters", "library")).to eq(meter(2, 3, 60, played: 1))
      expect(all.fetch("games").pluck("game_id")).to eq([ viewtiful.game_id, shadow.game_id, okami.game_id ])
    end

    it "refuses an unknown role" do
      get "/api/v1/companies/#{capcom.company_id}/progress", params: { role: "ported" },
        headers: auth_headers_for(member)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_role")
    end
  end
  describe "reading another member, and the gate" do
    let(:other) { create(:user) }

    before do
      on(ps2, okami)
      complete(okami, on: ps2, user: other)
    end

    it "reads any member's meters" do
      expect(progress(user_id: other.user_id)).to include("user_id" => other.user_id,
        "meters" => include("library" => meter(1, 1, 0)))
    end

    it "404s for an unknown member, Platform or Company" do
      get "/api/v1/platforms/#{ps2.platform_id}/progress", params: { user_id: "1" },
        headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
      get "/api/v1/platforms/999999999/progress", headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
      get "/api/v1/companies/999999999/progress", headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
    end

    it "refuses more than one user_id" do
      get "/api/v1/platforms/#{ps2.platform_id}/progress", params: { user_id: [ other.user_id, member.user_id ] },
        headers: auth_headers_for(member)

      expect(response).to have_http_status(:bad_request)
      expect(json).to include("error" => "invalid_user_id")
    end

    it "404s for an unknown Company before judging the role" do
      get "/api/v1/companies/999999999/progress", params: { role: "ported" }, headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)

      get "/api/v1/companies/999999999/progress/members", params: { role: "ported" },
        headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
    end

    it "needs the bot to name the member" do
      get "/api/v1/platforms/#{ps2.platform_id}/progress", headers: service_headers
      expect(response).to have_http_status(:bad_request)

      get "/api/v1/platforms/#{ps2.platform_id}/progress", params: { user_id: other.user_id },
        headers: service_headers
      expect(response).to have_http_status(:ok)
    end

    it "requires authentication" do
      get "/api/v1/platforms/#{ps2.platform_id}/progress"

      expect(response).to have_http_status(:unauthorized)
    end

    it "is not found for anyone when Off" do
      set_feature_flag("library_progress", "off")
      admin = create(:user, role_admin: true)

      [ member, admin ].each do |user|
        get "/api/v1/platforms/#{ps2.platform_id}/progress", headers: auth_headers_for(user)
        expect(response).to have_http_status(:not_found)
        expect(json).to eq("error" => "not_found")
      end
    end

    it "answers only staff in Preview" do
      set_feature_flag("library_progress", "preview")

      get "/api/v1/companies/#{create(:company).company_id}/progress", headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
      expect(progress(as: create(:user, role_admin: true), user_id: other.user_id).dig("meters", "library"))
        .to eq(meter(1, 1, 0))
    end

    it "answers every member when Live" do
      set_feature_flag("library_progress", "live")

      expect(progress.dig("meters", "library")).to eq(meter(0, 1, 0))
    end
  end

  it "reads in a bounded number of queries, however many games, genres and completions" do
    count_queries = lambda do
      queries = []
      callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { progress }
      queries.size
    end
    add_game = lambda do
      game = create(:game, initial_release_date: Time.utc(2001, 1, 1))
      on(ps2, game)
      create(:game_genre, game: game, genre: create(:genre))
      GamedbGameTheme.create!(game: game, theme: create(:theme))
      create(:game_image, :primary, game: game)
      complete(game, on: create(:platform))
      manual(game, 30, on: ps2)
    end

    add_game.call
    count_queries.call
    few = count_queries.call
    5.times { add_game.call }

    expect(count_queries.call).to eq(few)
  end
end
