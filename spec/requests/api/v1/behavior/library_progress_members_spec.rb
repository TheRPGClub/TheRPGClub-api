# frozen_string_literal: true

require "rails_helper"

# Library Progress, the community side (spec api#539, ticket api#543;
# GLOSSARY.md "Platform", "Company", "Library", "Game Completion",
# "Playtime"): the members leaderboard, the wall of who completed each game,
# and the club meter. Platform pages count strictly; Company pages count any
# Game Completion and follow the role switch. Behind the `library_progress`
# Feature.
RSpec.describe "Library Progress members", type: :request do
  let(:member) { create(:user, global_name: "Mara") }
  let(:ps2) { create(:platform, platform_name: "PlayStation 2") }
  let(:ps5) { create(:platform, platform_name: "PlayStation 5") }

  def game_on(platform, title, year)
    game = create(:game, title: title, initial_release_date: Time.utc(year, 6, 1))
    create(:game_platform, game: game, platform: platform)
    game
  end

  def complete(user, game, on: ps2)
    create(:completion, user: user, game: game, platform_id: on&.platform_id)
  end

  def manual(user, game, minutes, on: ps2)
    create(:manual_playtime, user: user, game: game, platform: on, minutes: minutes)
  end

  def community(platform = ps2, as: member)
    get "/api/v1/platforms/#{platform.platform_id}/progress/members", headers: auth_headers_for(as)
    expect(response).to have_http_status(:ok)
    json.fetch("data")
  end

  describe "GET /platforms/:id/progress/members" do
    let!(:ico) { game_on(ps2, "Ico", 2001) }
    let!(:okami) { game_on(ps2, "Okami", 2006) }
    let!(:persona) { game_on(ps2, "Persona 4", 2008) }

    it "ranks members by completed count, then hours on the Platform" do
      ivo = create(:user, global_name: "Ivo")
      sol = create(:user, global_name: "Sol")
      complete(member, ico)
      manual(member, ico, 600)
      complete(ivo, ico)
      complete(ivo, okami)
      complete(sol, persona)
      manual(sol, persona, 900)
      manual(sol, okami, 120, on: ps5)

      members = community.fetch("members")

      expect(members.map { |row| row.dig("user", "user_id") }).to eq([ ivo.user_id, sol.user_id, member.user_id ])
      expect(members.first).to include("meter" => { "done" => 2, "total" => 3, "playtime_minutes" => 0 })
      expect(members.second).to include("meter" => { "done" => 1, "total" => 3, "playtime_minutes" => 900 })
      expect(members.first.fetch("user")).to include("global_name" => "Ivo", "avatar_url" => "/api/v1/users/#{ivo.user_id}/avatar")
    end

    it "breaks a tie on completed count by hours, then by member id" do
      ivo = create(:user, user_id: "200000000000000002")
      sol = create(:user, user_id: "200000000000000001")
      lee = create(:user, user_id: "200000000000000003")
      [ ivo, sol, lee ].each { |user| complete(user, ico) }
      manual(lee, ico, 60)

      ids = community.fetch("members").map { |row| row.dig("user", "user_id") }

      expect(ids).to eq([ lee.user_id, sol.user_id, ivo.user_id ])
    end

    it "lists only current members with a completion or Playtime counted on the Platform" do
      gone = create(:user, server_left_at: 1.day.ago)
      elsewhere = create(:user)
      no_platform = create(:user)
      player = create(:user)
      complete(gone, ico)
      complete(elsewhere, ico, on: ps5)
      manual(elsewhere, ico, 300, on: ps5)
      complete(no_platform, okami, on: nil)
      manual(player, okami, 45)

      data = community

      expect(data.fetch("members")).to match([
        include("user" => include("user_id" => player.user_id), "meter" => { "done" => 0, "total" => 3, "playtime_minutes" => 45 })
      ])
      expect(data.fetch("club")).to eq("done" => 0, "total" => 3)
    end

    it "walls each game, in Library order, with the members who completed it on the Platform" do
      ivo = create(:user)
      gone = create(:user, server_left_at: 1.day.ago)
      complete(member, okami)
      complete(ivo, okami)
      complete(ivo, ico)
      complete(member, persona, on: ps5)
      complete(member, ico, on: nil)
      complete(gone, persona)

      games = community.fetch("games")

      expect(games).to match([
        include("game_id" => ico.game_id, "title" => "Ico", "date" => "2001-06-01", "date_precision" => "day",
          "completed_by" => [ ivo.user_id ]),
        include("game_id" => okami.game_id, "completed_by" => [ ivo.user_id, member.user_id ]),
        include("game_id" => persona.game_id, "completed_by" => [])
      ])
      expect(games.first).to have_key("cover_url")
    end

    it "fills the club meter with the games at least one member completed on the Platform" do
      ivo = create(:user)
      complete(member, ico)
      complete(ivo, ico)
      complete(ivo, okami, on: ps5)

      expect(community.fetch("club")).to eq("done" => 1, "total" => 3)
    end

    it "leaves Upcoming games and Add-ons out of the wall, the meters and the club meter" do
      ico.update!(igdb_id: 910_001)
      dlc = create(:game, title: "Ico DLC", parent_igdb_id: 910_001, initial_release_date: Time.utc(2002, 1, 1))
      create(:game_platform, game: dlc, platform: ps2)
      soon = create(:game, title: "Soon")
      create(:release, game: soon, platform: ps2, region: create(:region), release_date: Date.new(ClubDay.today.year + 2, 1, 1),
        date_precision: "year")
      complete(member, ico)
      complete(member, dlc)
      complete(member, soon)
      manual(member, soon, 500)

      data = community

      expect(data.fetch("games").pluck("game_id")).to eq([ ico.game_id, okami.game_id, persona.game_id ])
      expect(data.fetch("club")).to eq("done" => 1, "total" => 3)
      expect(data.fetch("members").first.fetch("meter")).to eq("done" => 1, "total" => 3, "playtime_minutes" => 0)
    end

    it "answers an empty Library" do
      expect(community(create(:platform))).to eq("club" => { "done" => 0, "total" => 0 }, "members" => [], "games" => [])
    end

    it "is not found for an unknown Platform" do
      get "/api/v1/platforms/0/progress/members", headers: auth_headers_for(member)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /companies/:id/progress/members" do
    let(:atlus) { create(:company, name: "Atlus") }
    let(:developed) { create(:game, title: "Persona 3", initial_release_date: Time.utc(2006, 7, 13)) }
    let(:published) { create(:game, title: "Odin Sphere", initial_release_date: Time.utc(2007, 5, 17)) }
    let(:ivo) { create(:user) }

    before do
      GamedbGameCompany.create!(game: developed, company: atlus, role: "Developer")
      GamedbGameCompany.create!(game: published, company: atlus, role: "Publisher")
      complete(member, developed, on: nil)
      manual(member, developed, 90, on: nil)
      manual(member, developed, 30, on: ps5)
      complete(ivo, published, on: ps5)
    end

    def company_community(role: nil)
      get "/api/v1/companies/#{atlus.company_id}/progress/members", params: { role: role }.compact,
        headers: auth_headers_for(member)
      expect(response).to have_http_status(:ok)
      json.fetch("data")
    end

    it "opens on Developed and counts any Game Completion and all Playtime, whatever the platform" do
      data = company_community

      expect(data.fetch("members")).to match([
        include("user" => include("user_id" => member.user_id), "meter" => { "done" => 1, "total" => 1, "playtime_minutes" => 120 })
      ])
      expect(data.fetch("games")).to match([ include("game_id" => developed.game_id, "completed_by" => [ member.user_id ]) ])
      expect(data.fetch("club")).to eq("done" => 1, "total" => 1)
    end

    it "follows the role switch" do
      expect(company_community(role: "published").fetch("members").map { |row| row.dig("user", "user_id") })
        .to eq([ ivo.user_id ])

      data = company_community(role: "all")

      expect(data.fetch("club")).to eq("done" => 2, "total" => 2)
      expect(data.fetch("games").pluck("game_id")).to eq([ developed.game_id, published.game_id ])
      expect(data.fetch("members").map { |row| row.dig("user", "user_id") }).to eq([ member.user_id, ivo.user_id ])
    end

    it "refuses an unknown role" do
      get "/api/v1/companies/#{atlus.company_id}/progress/members", params: { role: "ported" },
        headers: auth_headers_for(member)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("error" => "invalid_role")
    end
  end

  describe "the Library Progress Feature" do
    let(:path) { "/api/v1/platforms/#{ps2.platform_id}/progress/members" }
    let(:admin) { create(:user, role_admin: true) }

    it "is not found for a member in Preview and Off" do
      %w[preview off].each do |state|
        set_feature_flag("library_progress", state)
        get path, headers: auth_headers_for(member)

        expect(response).to have_http_status(:not_found), "member got #{response.status} in #{state}"
      end
    end

    it "answers staff in Preview and a member when Live" do
      set_feature_flag("library_progress", "preview")
      get path, headers: auth_headers_for(admin)
      expect(response).to have_http_status(:ok)

      set_feature_flag("library_progress", "live")
      get path, headers: auth_headers_for(member)
      expect(response).to have_http_status(:ok)
    end
  end

  describe "query count" do
    def queries
      count = 0
      callback = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
      count
    end

    def library(platform, games:, members:)
      game_ids = Array.new(games) { |n| game_on(platform, "Game #{n}", 1990 + (n % 30)).game_id }
      Array.new(members) { create(:user) }.each do |user|
        UserGameCompletion.insert_all!(game_ids.first(games / 2).map do |game_id|
          { user_id: user.user_id, gamedb_game_id: game_id, platform_id: platform.platform_id,
            completion_type: "Main Story", completed_at: Time.current }
        end)
        UserGameManualPlaytime.insert_all!(game_ids.map do |game_id|
          { user_id: user.user_id, gamedb_game_id: game_id, platform_id: platform.platform_id, minutes: 10 }
        end)
      end
    end

    it "stays bounded for a Library of 200 games and 30 members" do
      small = create(:platform)
      large = create(:platform)
      library(small, games: 2, members: 1)
      library(large, games: 200, members: 30)
      community(small)

      few = queries { community(small) }
      many = queries { community(large) }

      expect(many).to eq(few)
      expect(json.dig("data", "members").size).to eq(30)
      expect(json.dig("data", "club")).to eq("done" => 100, "total" => 200)
    end
  end
end
