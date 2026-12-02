# frozen_string_literal: true

require "rails_helper"

# The /platforms and /companies indexes (spec api#539, ticket api#544;
# GLOSSARY.md "Platform", "Company", "Library"): each Platform or Company
# with a Library as a tile, with its counts, up to eight covers, its years
# and the viewer's progress when Library Progress is open to them.
RSpec.describe "Library indexes", type: :request do
  let(:member) { create(:user) }

  # Image URLs render only with a public base URL configured.
  around do |example|
    original = ENV.fetch("BACKBLAZE_PUBLIC_BASE_URL", nil)
    ENV["BACKBLAZE_PUBLIC_BASE_URL"] = "https://cdn.example.test/club"
    example.run
  ensure
    original.nil? ? ENV.delete("BACKBLAZE_PUBLIC_BASE_URL") : ENV["BACKBLAZE_PUBLIC_BASE_URL"] = original
  end

  def game(title, year: nil, parent: nil, cover: true)
    record = create(:game, title: title, initial_release_date: year && Time.utc(year, 6, 1),
      parent_igdb_id: parent&.igdb_id)
    create(:game_image, :primary, game: record) if cover
    record
  end

  def on(platform, *games) = games.each { |record| create(:game_platform, game: record, platform: platform) }

  def made(company, record, *roles) = roles.each { |role| GamedbGameCompany.create!(game: record, company: company, role: role) }

  def browse(kind, as: member, **params)
    get "/api/v1/#{kind}/browse", params: params, headers: auth_headers_for(as)
    expect(response).to have_http_status(:ok)
    json
  end

  def names(body) = body.fetch("data").pluck("name")

  describe "a Platform's tile" do
    let(:ps2) { create(:platform, platform_name: "PlayStation 2", platform_abbreviation: "PS2") }
    let!(:ico) { game("Ico", year: 2001) }
    let!(:okami) { game("Okami", year: 2006) }
    let!(:fumito) { game("Shadow of the Colossus", year: 2005) }
    let!(:no_cover) { game("Rule of Rose", year: 2006, cover: false) }

    before do
      okami.update!(igdb_id: 9_001)
      on(ps2, ico, okami, fumito, no_cover)
      on(ps2, game("Okami Art Book", year: 2007, parent: okami))
      on(ps2, game("PS2 Revival", year: 2099), game("Announced"))
    end

    it "counts its games, Upcoming games and Add-ons apart, and spans the counted games' years" do
      row = browse("platforms").fetch("data").sole

      expect(row).to include("id" => ps2.platform_id, "name" => "PlayStation 2", "abbreviation" => "PS2",
        "games_count" => 4, "upcoming_count" => 2, "add_ons_count" => 1, "first_year" => 2001, "latest_year" => 2006)
    end

    it "gives covers of counted games, the club's most completed first, then newest" do
      create(:completion, user: create(:user), game: ico, platform_id: ps2.platform_id)
      create(:completion, user: create(:user), game: ico, platform_id: ps2.platform_id)
      create(:completion, user: member, game: fumito, platform_id: ps2.platform_id)

      covers = browse("platforms").fetch("data").sole.fetch("covers")

      expect(covers.pluck("game_id")).to eq([ ico.game_id, fumito.game_id, okami.game_id ])
      expect(covers.first).to include("title" => "Ico", "cover_url" => be_present)
    end

    it "gives up to eight covers, for the tile's 4x2 grid" do
      on(ps2, *(1..6).map { |n| game("Katamari #{n}", year: 2004 + n) })

      covers = browse("platforms").fetch("data").sole.fetch("covers")

      expect(covers.size).to eq(8)
      expect(covers.pluck("title")).not_to include("Ico")
    end

    it "ranks covers by current members' Completions on the Platform only" do
      create(:completion, user: member, game: ico, platform_id: ps2.platform_id)
      2.times { create(:completion, user: create(:user, server_left_at: 1.day.ago), game: okami) }
      ps4 = create(:platform)
      2.times { create(:completion, user: create(:user), game: fumito, platform_id: ps4.platform_id) }

      covers = browse("platforms").fetch("data").sole.fetch("covers")

      expect(covers.pluck("game_id")).to eq([ ico.game_id, okami.game_id, fumito.game_id ])
    end
  end

  describe "listing Platforms" do
    let!(:snes) { create(:platform, platform_name: "Super Nintendo", platform_abbreviation: "SNES") }
    let!(:gba) { create(:platform, platform_name: "Game Boy Advance", platform_abbreviation: "GBA") }
    let!(:dreamcast) { create(:platform, platform_name: "Dreamcast", platform_abbreviation: "DC") }
    let!(:numbered) { create(:platform, platform_name: "3DO Interactive Multiplayer", platform_abbreviation: "3DO") }
    let!(:switch2) { create(:platform, platform_name: "Nintendo Switch 2", platform_abbreviation: "NS2") }

    before do
      create(:platform, platform_name: "Amiga CD32")
      on(snes, *3.times.map { |n| game("SNES #{n}", year: 1991 + n) })
      on(gba, *2.times.map { |n| game("GBA #{n}", year: 2001 + n) })
      on(dreamcast, game("Shenmue", year: 1999))
      create(:release, game: game("Road Rash", year: 1994), platform: numbered, region: create(:region),
        release_date: Date.new(1994, 3, 1), date_precision: "day")
      on(switch2, game("Switch 2 Launch", year: 2099))
    end

    it "lists only Platforms with a game in their Library, A to Z by default" do
      expect(names(browse("platforms"))).to eq([
        "3DO Interactive Multiplayer", "Dreamcast", "Game Boy Advance", "Nintendo Switch 2", "Super Nintendo"
      ])
    end

    it "sorts by most games, Upcoming games aside" do
      expect(names(browse("platforms", sort: "games"))).to eq([
        "Super Nintendo", "Game Boy Advance", "3DO Interactive Multiplayer", "Dreamcast", "Nintendo Switch 2"
      ])
    end

    it "sorts by first year, a Platform with only Upcoming games last" do
      expect(names(browse("platforms", sort: "year"))).to eq([
        "Super Nintendo", "3DO Interactive Multiplayer", "Dreamcast", "Game Boy Advance", "Nintendo Switch 2"
      ])
    end

    it "searches names and abbreviations with q" do
      expect(names(browse("platforms", q: "nintendo"))).to eq([ "Nintendo Switch 2", "Super Nintendo" ])
      expect(names(browse("platforms", q: "gba"))).to eq([ "Game Boy Advance" ])
    end

    it "filters by starting letter, and # for names that don't start with one" do
      expect(names(browse("platforms", letter: "d"))).to eq([ "Dreamcast" ])
      expect(names(browse("platforms", letter: "#"))).to eq([ "3DO Interactive Multiplayer" ])
    end

    it "pages" do
      body = browse("platforms", per: 2, page: 2)

      expect(names(body)).to eq([ "Game Boy Advance", "Nintendo Switch 2" ])
      expect(body.fetch("meta")).to include("page" => 2, "pages" => 3, "count" => 5, "per" => 2)
    end

    it "leaves out a Platform holding only Add-ons" do
      parent = game("Parent", year: 2000)
      parent.update!(igdb_id: 9_100)
      on(create(:platform, platform_name: "Add-on Shelf"), game("Expansion", year: 2001, parent: parent))

      expect(names(browse("platforms"))).not_to include("Add-on Shelf")
      expect(names(browse("platforms"))).to include("Nintendo Switch 2")
    end

    it "gives a Platform with only Upcoming games no years" do
      expect(browse("platforms", q: "switch").fetch("data").sole).to include("games_count" => 0,
        "upcoming_count" => 1, "first_year" => nil, "latest_year" => nil, "covers" => [])
    end

    it "refuses an unknown sort or letter" do
      get "/api/v1/platforms/browse", params: { sort: "plays" }, headers: auth_headers_for(member)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_sort")

      get "/api/v1/platforms/browse", params: { letter: [ "a" ] }, headers: auth_headers_for(member)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_letter")
    end

    it "reads a page in a bounded number of queries, however many Platforms and games it holds" do
      count_queries = lambda do
        queries = []
        callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { browse("platforms", sort: "games") }
        queries.size
      end
      count_queries.call # warms the per-process caches (Feature states, session)
      few = count_queries.call

      4.times do |n|
        platform = create(:platform, platform_name: "More #{n}")
        games = 3.times.map { |m| game("More #{n}.#{m}", year: 2000 + m) }
        on(platform, *games)
        create(:completion, user: member, game: games.first, platform_id: platform.platform_id)
      end

      expect(count_queries.call).to eq(few)
    end

    it "requires a session" do
      get "/api/v1/platforms/browse"

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "listing Companies" do
    let!(:atlus) { create(:company, name: "Atlus") }
    let!(:sega) { create(:company, name: "Sega") }
    let!(:devolver) { create(:company, name: "Devolver Digital") }

    before do
      create(:company, name: "Acclaim")
      made(atlus, game("Persona 3", year: 2006), "Developer", "Publisher")
      made(atlus, game("Persona 4", year: 2008), "Developer")
      made(atlus, game("Odin Sphere", year: 2007), "Publisher")
      made(sega, game("Sonic", year: 1991), "Developer")
      made(devolver, game("Hotline Miami", year: 2012), "Publisher")
      made(devolver, game("Katana Zero", year: 2019), "Publisher")
    end

    it "counts the games each developed, leaving out Companies that developed none" do
      data = browse("companies").fetch("data")

      expect(data.map { |row| row.values_at("name", "games_count") }).to eq([ [ "Atlus", 2 ], [ "Sega", 1 ] ])
      expect(data.first).to include("id" => atlus.company_id, "abbreviation" => nil,
        "first_year" => 2006, "latest_year" => 2008)
    end

    it "counts the games each published, or all its games once, with role" do
      published = browse("companies", role: "published", sort: "games").fetch("data")
      all = browse("companies", role: "all").fetch("data")

      expect(published.map { |row| row.values_at("name", "games_count") }).to eq([ [ "Atlus", 2 ], [ "Devolver Digital", 2 ] ])
      expect(all.map { |row| row.values_at("name", "games_count") })
        .to eq([ [ "Atlus", 3 ], [ "Devolver Digital", 2 ], [ "Sega", 1 ] ])
    end

    it "refuses an unknown role" do
      get "/api/v1/companies/browse", params: { role: "ported" }, headers: auth_headers_for(member)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_role")
    end

    it "searches, filters by letter and sorts by most games" do
      expect(names(browse("companies", q: "SEG"))).to eq([ "Sega" ])
      expect(names(browse("companies", letter: "a"))).to eq([ "Atlus" ])
      expect(names(browse("companies", sort: "games"))).to eq([ "Atlus", "Sega" ])
    end
  end

  describe "the viewer's progress" do
    let(:ps2) { create(:platform, platform_name: "PlayStation 2") }
    let(:ps4) { create(:platform, platform_name: "PlayStation 4") }
    let(:square) { create(:company, name: "Square") }
    let(:ffx) { game("Final Fantasy X", year: 2001) }
    let(:ffxii) { game("Final Fantasy XII", year: 2006) }

    before do
      on(ps2, ffx, ffxii)
      on(ps4, ffx)
      made(square, ffx, "Developer")
      made(square, ffxii, "Developer")
      create(:completion, user: member, game: ffx, platform_id: ps4.platform_id)
      create(:completion, user: member, game: ffxii, platform_id: ps2.platform_id)
      create(:completion, user: create(:user), game: ffx, platform_id: ps2.platform_id)
    end

    it "counts a Platform's games strictly: only Completions recorded on it" do
      data = browse("platforms").fetch("data")

      expect(data.map { |row| row.values_at("name", "progress") }).to eq([
        [ "PlayStation 2", { "done" => 1, "played" => 0, "total" => 2 } ],
        [ "PlayStation 4", { "done" => 1, "played" => 0, "total" => 1 } ]
      ])
    end

    it "counts any Completion on a Company" do
      expect(browse("companies").fetch("data").sole)
        .to include("progress" => { "done" => 2, "played" => 0, "total" => 2 })
    end

    it "counts games played but not completed, a Platform's strictly by Playtime on it" do
      create(:manual_playtime, user: member, game: ffx, platform: ps2, minutes: 600)
      create(:manual_playtime, user: member, game: ffx, platform: ps4, minutes: 60)
      create(:manual_playtime, user: member, game: ffxii, platform: ps4, minutes: 60)
      sly = game("Sly Cooper", year: 2002)
      on(ps2, sly)
      made(square, sly, "Developer")
      create(:manual_playtime, user: member, game: sly, platform: nil, minutes: 30)

      data = browse("platforms").fetch("data")

      expect(data.map { |row| row.values_at("name", "progress") }).to eq([
        [ "PlayStation 2", { "done" => 1, "played" => 1, "total" => 3 } ],
        [ "PlayStation 4", { "done" => 1, "played" => 0, "total" => 1 } ]
      ])
      expect(browse("companies").fetch("data").sole)
        .to include("progress" => { "done" => 2, "played" => 1, "total" => 3 })
    end

    it "leaves progress out when Library Progress isn't open to the viewer" do
      set_feature_flag("library_progress", "preview")

      expect(browse("platforms").fetch("data")).to all(satisfy { |row| !row.key?("progress") })
      expect(browse("companies", as: create(:user, role_admin: true)).fetch("data").sole)
        .to include("progress" => { "done" => 0, "played" => 0, "total" => 2 })
    end

    it "leaves progress out for the bot, which has no viewer" do
      get "/api/v1/platforms/browse", headers: service_headers

      expect(json.fetch("data")).to all(satisfy { |row| !row.key?("progress") })
    end
  end
end
