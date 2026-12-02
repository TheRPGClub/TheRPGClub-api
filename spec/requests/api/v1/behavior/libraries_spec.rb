# frozen_string_literal: true

require "rails_helper"

# A Platform's or Company's Library (spec api#539, ticket api#541; GLOSSARY.md
# "Platform", "Company", "Library", "Add-on", "Release", "Date Precision"):
# the Games view read. Members only, behind no Feature.
RSpec.describe "Libraries", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:member) { create(:user) }
  let(:ps2) { create(:platform, platform_name: "PlayStation 2") }
  let(:japan) { create(:region) }
  let(:europe) { create(:region) }

  def on(platform, game)
    create(:game_platform, game: game, platform: platform)
  end

  def released(game, platform, date, precision = "day", region: japan)
    create(:release, game: game, platform: platform, region: region, release_date: date, date_precision: precision)
  end

  def library(platform = ps2)
    get "/api/v1/platforms/#{platform.platform_id}/library", headers: auth_headers_for(member)
    expect(response).to have_http_status(:ok)
    json.fetch("data")
  end

  describe "GET /platforms/:id/library" do
    it "dates each game by its earliest Release on the Platform across regions" do
      game = create(:game, title: "Okami", initial_release_date: Time.utc(2006, 4, 20))
      on(ps2, game)
      released(game, ps2, Date.new(2006, 4, 20))
      released(game, ps2, Date.new(2006, 9, 1), region: europe)
      released(game, create(:platform), Date.new(2005, 1, 1), "year")

      expect(library.fetch("games")).to match([
        include("game_id" => game.game_id, "title" => "Okami", "date" => "2006-04-20", "date_precision" => "day")
      ])
    end

    it "falls back to the game's first release date anywhere when it has no Release on the Platform" do
      linked_only = create(:game, title: "Linked Only", initial_release_date: Time.utc(2001, 3, 1))
      on(ps2, linked_only)
      elsewhere = create(:game, title: "Released Elsewhere", initial_release_date: Time.utc(2003, 1, 1))
      on(ps2, elsewhere)
      released(elsewhere, create(:platform), Date.new(2002, 1, 1), "quarter")

      expect(library.fetch("games")).to match([
        include("game_id" => linked_only.game_id, "date" => "2001-03-01", "date_precision" => "day"),
        include("game_id" => elsewhere.game_id, "date" => "2002-01-01", "date_precision" => "quarter")
      ])
    end

    it "holds a game with a Release on the Platform even when it isn't linked to it" do
      game = create(:game, title: "Released Only")
      released(game, ps2, Date.new(2004, 5, 1), "month")

      expect(library.fetch("games")).to match([
        include("game_id" => game.game_id, "date" => "2004-05-01", "date_precision" => "month")
      ])
    end

    it "prefers the more precise Release on one date" do
      game = create(:game)
      on(ps2, game)
      released(game, ps2, Date.new(2005, 1, 1), "year")
      released(game, ps2, Date.new(2005, 1, 1), "day", region: europe)

      expect(library.fetch("games").first).to include("date" => "2005-01-01", "date_precision" => "day")
    end

    it "prefers a precise Release inside a vague one's period, so a game out already isn't Upcoming" do
      game = create(:game)
      on(ps2, game)
      released(game, ps2, Date.new(2026, 1, 1), "year")
      released(game, ps2, Date.new(2026, 3, 5), "day", region: europe)

      data = travel_to(Time.utc(2026, 11, 17, 17)) { library }

      expect(data.fetch("games")).to match([
        include("game_id" => game.game_id, "date" => "2026-03-05", "date_precision" => "day")
      ])
      expect(data).to include("games_count" => 1, "upcoming_count" => 0)
    end

    it "falls back to the first release anywhere by the period that ends first" do
      game = create(:game)
      on(ps2, game)
      elsewhere = create(:platform)
      released(game, elsewhere, Date.new(2026, 1, 1), "year")
      released(game, elsewhere, Date.new(2026, 3, 5), "day", region: europe)

      data = travel_to(Time.utc(2026, 11, 17, 17)) { library }

      expect(data.fetch("games")).to match([
        include("game_id" => game.game_id, "date" => "2026-03-05", "date_precision" => "day")
      ])
    end

    it "keeps an earlier vague Release whose period ends before a precise one" do
      game = create(:game)
      on(ps2, game)
      released(game, ps2, Date.new(2025, 1, 1), "year")
      released(game, ps2, Date.new(2026, 3, 5), "day", region: europe)

      expect(library.fetch("games").first).to include("date" => "2025-01-01", "date_precision" => "year")
    end

    it "puts TBA and future games in Upcoming, out of the counts, TBA last" do
      out = create(:game, title: "Out", initial_release_date: Time.utc(2001, 1, 1))
      on(ps2, out)
      last_month = create(:game, title: "Last Month")
      released(last_month, ps2, Date.new(2026, 10, 1), "month")
      tba = create(:game, title: "Announced")
      on(ps2, tba)
      tba_here = create(:game, title: "Coming Here", initial_release_date: Time.utc(2010, 1, 1))
      released(tba_here, ps2, nil, "tba")
      released(tba_here, create(:platform), Date.new(2010, 1, 1))
      next_year = create(:game, title: "Next Year")
      released(next_year, ps2, Date.new(2027, 1, 1), "year")
      this_quarter = create(:game, title: "This Quarter")
      released(this_quarter, ps2, Date.new(2026, 10, 1), "quarter")
      tomorrow = create(:game, title: "Tomorrow")
      released(tomorrow, ps2, Date.new(2026, 11, 18))

      data = travel_to(Time.utc(2026, 11, 17, 17)) { library }

      expect(data.fetch("games").pluck("game_id")).to eq([ out.game_id, last_month.game_id ])
      expect(data.fetch("upcoming").pluck("game_id")).to eq([
        this_quarter.game_id, tomorrow.game_id, next_year.game_id, tba.game_id, tba_here.game_id
      ])
      expect(data.fetch("upcoming").last).to include("date" => nil, "date_precision" => "tba")
      expect(data).to include("games_count" => 2, "upcoming_count" => 5, "first_year" => 2001, "latest_year" => 2026)
    end

    it "counts a game released today" do
      game = create(:game)
      released(game, ps2, Date.new(2026, 11, 17))

      expect(travel_to(Time.utc(2026, 11, 17, 17)) { library }).to include("games_count" => 1, "upcoming_count" => 0)
    end

    it "nests Add-ons under their parent and leaves them out of the counts" do
      parent = create(:game, title: "Persona 3 FES", igdb_id: 900_001, initial_release_date: Time.utc(2008, 4, 22))
      on(ps2, parent)
      dlc = create(:game, title: "Persona 3 FES Answer", parent_igdb_id: 900_001, initial_release_date: Time.utc(2008, 5, 1))
      on(ps2, dlc)
      loose = create(:game, title: "Orphan DLC", parent_igdb_id: 900_999, parent_game_name: "Elsewhere")
      on(ps2, loose)

      data = library

      expect(data).to include("games_count" => 1, "add_ons_count" => 2, "upcoming_count" => 0)
      expect(data.fetch("games")).to match([
        include("game_id" => parent.game_id, "add_ons" => [
          include("game_id" => dlc.game_id, "date" => "2008-05-01", "upcoming" => false)
        ])
      ])
      expect(data.fetch("other_add_ons")).to match([
        include("game_id" => loose.game_id, "parent_game_name" => "Elsewhere", "upcoming" => true)
      ])
    end

    it "gives each game its genres and themes, by name" do
      game = create(:game, initial_release_date: Time.utc(2001, 1, 1))
      on(ps2, game)
      rpg = create(:genre, name: "Role-playing (RPG)")
      adventure = create(:genre, name: "Adventure")
      fantasy = create(:theme, name: "Fantasy")
      create(:game_genre, game: game, genre: rpg)
      create(:game_genre, game: game, genre: adventure)
      GamedbGameTheme.create!(game: game, theme: fantasy)

      expect(library.fetch("games").first).to include(
        "genres" => [ { "genre_id" => adventure.genre_id, "name" => "Adventure" },
                      { "genre_id" => rpg.genre_id, "name" => "Role-playing (RPG)" } ],
        "themes" => [ { "theme_id" => fantasy.theme_id, "name" => "Fantasy" } ]
      )
    end

    it "heads the Library with the Platform's name" do
      expect(library).to include("kind" => "platform", "id" => ps2.platform_id, "name" => "PlayStation 2",
        "role" => nil, "games_count" => 0, "first_year" => nil, "latest_year" => nil,
        "games" => [], "upcoming" => [], "other_add_ons" => [])
    end

    it "reads in a bounded number of queries, however many games it holds" do
      count_queries = lambda do
        queries = []
        callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { library }
        queries.size
      end
      add_game = lambda do
        game = create(:game, initial_release_date: Time.utc(2001, 1, 1))
        on(ps2, game)
        create(:game_genre, game: game, genre: create(:genre))
        create(:game_image, :primary, game: game)
      end

      add_game.call
      count_queries.call
      few = count_queries.call
      3.times { add_game.call }

      expect(count_queries.call).to eq(few)
    end

    it "404s for an unknown Platform" do
      get "/api/v1/platforms/999999999/library", headers: auth_headers_for(member)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      get "/api/v1/platforms/#{ps2.platform_id}/library"

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "GET /companies/:id/library" do
    let(:atlus) { create(:company, name: "Atlus") }
    let(:developed) { create(:game, title: "Developed", initial_release_date: Time.utc(2004, 1, 1)) }
    let(:published) { create(:game, title: "Published", initial_release_date: Time.utc(2006, 1, 1)) }
    let(:both) { create(:game, title: "Both", initial_release_date: Time.utc(2008, 1, 1)) }

    before do
      GamedbGameCompany.create!(game: developed, company: atlus, role: "Developer")
      GamedbGameCompany.create!(game: published, company: atlus, role: "Publisher")
      GamedbGameCompany.create!(game: both, company: atlus, role: "Developer")
      GamedbGameCompany.create!(game: both, company: atlus, role: "Publisher")
    end

    def company_library(role: nil)
      get "/api/v1/companies/#{atlus.company_id}/library", params: { role: role }.compact,
        headers: auth_headers_for(member)
      expect(response).to have_http_status(:ok)
      json.fetch("data")
    end

    it "opens on the games the Company developed" do
      data = company_library

      expect(data).to include("kind" => "company", "id" => atlus.company_id, "name" => "Atlus", "role" => "developed",
        "games_count" => 2, "first_year" => 2004, "latest_year" => 2008)
      expect(data.fetch("games").pluck("game_id")).to eq([ developed.game_id, both.game_id ])
    end

    it "takes the games it published" do
      expect(company_library(role: "published").fetch("games").pluck("game_id")).to eq([ published.game_id, both.game_id ])
    end

    it "takes all its games, each once" do
      data = company_library(role: "all")

      expect(data.fetch("games").pluck("game_id")).to eq([ developed.game_id, published.game_id, both.game_id ])
      expect(data).to include("role" => "all", "games_count" => 3)
    end

    it "dates a game by its first release date anywhere" do
      ps2_release = create(:release, game: developed, platform: ps2, region: japan, release_date: Date.new(2003, 7, 1),
        date_precision: "month")

      expect(company_library.fetch("games").first).to include("game_id" => developed.game_id,
        "date" => ps2_release.release_date.iso8601, "date_precision" => "month")
    end

    it "puts a game with no date in Upcoming" do
      tba = create(:game, title: "TBA")
      GamedbGameCompany.create!(game: tba, company: atlus, role: "Developer")

      data = company_library

      expect(data.fetch("upcoming").pluck("game_id")).to eq([ tba.game_id ])
      expect(data).to include("games_count" => 2, "upcoming_count" => 1)
    end

    it "refuses an unknown role" do
      get "/api/v1/companies/#{atlus.company_id}/library", params: { role: "ported" }, headers: auth_headers_for(member)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_role")
    end

    it "404s for an unknown Company" do
      get "/api/v1/companies/999999999/library", headers: auth_headers_for(member)

      expect(response).to have_http_status(:not_found)
    end
  end
end
