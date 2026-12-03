# frozen_string_literal: true

require "rails_helper"

# Gamedb::ProgressTally (ticket api#540, spec api#539): how far members have
# got through any set of GameDB games, under one of two counting rules.
RSpec.describe Gamedb::ProgressTally do
  let(:member) { create(:user) }
  let(:chrono) { create(:game, igdb_id: 1001) }
  let(:secret) { create(:game, igdb_id: 1002) }

  def meter(done, total, minutes) = { done: done, total: total, playtime_minutes: minutes }

  describe "counting any Game Completion" do
    it "counts a game once however many Completions, with all its Playtime" do
      create(:completion, user: member, game: chrono)
      create(:completion, user: member, game: chrono, completion_type: "Completionist")
      create(:manual_playtime, user: member, game: chrono, platform: nil, minutes: 90)
      create(:manual_playtime, user: member, game: secret, platform: nil, minutes: 30)

      tally = described_class.new([ chrono.game_id, secret.game_id ])

      expect(tally.meter(member.user_id)).to eq(meter(1, 2, 120))
      expect(tally.completion_type(member.user_id, chrono.game_id)).to eq("Completionist")
      expect(tally.done?(member.user_id, secret.game_id)).to be(false)
      expect(tally.played(member.user_id)).to eq(1)
    end

    it "leaves Add-ons out, even from a subset asked for by hand" do
      dlc = create(:game, parent_igdb_id: chrono.igdb_id)
      create(:completion, user: member, game: dlc)
      create(:manual_playtime, user: member, game: dlc, platform: nil, minutes: 45)

      tally = described_class.new([ chrono.game_id, dlc.game_id ])

      expect(tally.game_ids).to eq([ chrono.game_id ])
      expect(tally.meter(member.user_id)).to eq(meter(0, 1, 0))
      expect(tally.meter(member.user_id, among: [ dlc.game_id ])).to eq(meter(0, 0, 0))
    end

    it "doesn't count an Alternate Version's Completion or Playtime for the other" do
      remaster = create(:game)
      low, high = [ chrono, remaster ].sort_by(&:game_id)
      GamedbGameAlternate.create!(game: low, alternate_game: high)
      create(:completion, user: member, game: remaster)
      create(:manual_playtime, user: member, game: remaster, platform: nil, minutes: 600)

      tally = described_class.new([ chrono.game_id ])

      expect(tally.meter(member.user_id)).to eq(meter(0, 1, 0))
    end
  end

  describe "counting only one Platform" do
    let!(:windows) { create(:platform, platform_name: "PC (Microsoft Windows)") }
    let!(:snes) { create(:platform, platform_name: "Super Nintendo Entertainment System") }
    let!(:switch) { create(:platform, platform_name: "Nintendo Switch") }

    def provider_set(user, provider:, minutes:, label:, game: chrono)
      account = UserLinkedAccount.find_by(user_id: user.user_id, provider: provider) ||
        create(:user_linked_account, user: user, provider: provider)
      set = create(:achievement_set, provider: provider, game: game, platform_label: label)
      create(:user_achievement_set_progress, linked_account: account, achievement_set: set, playtime_minutes: minutes)
    end

    def tally(on: snes) = described_class.new([ chrono.game_id, secret.game_id ], platform_id: on.platform_id)

    it "counts only Game Completions recorded on that Platform" do
      create(:completion, user: member, game: chrono, platform_id: snes.platform_id)
      create(:completion, user: member, game: secret, platform_id: switch.platform_id, completion_type: "Completionist")
      create(:completion, user: member, game: secret, platform_id: nil)

      expect(tally.meter(member.user_id)).to eq(meter(1, 2, 0))
      expect(tally.completion_type(member.user_id, secret.game_id)).to be_nil
      expect(tally(on: switch).completion_type(member.user_id, secret.game_id)).to eq("Completionist")
    end

    it "counts Manual Playtime on the Platform and Provider figures that resolve to it, not unresolved labels" do
      create(:manual_playtime, user: member, game: chrono, platform: snes, minutes: 30)
      create(:manual_playtime, user: member, game: chrono, platform: switch, minutes: 500)
      create(:manual_playtime, user: member, game: chrono, platform: nil, minutes: 700)
      provider_set(member, provider: "retroachievements", minutes: 120, label: "SNES/Super Famicom")
      provider_set(member, provider: "steam", minutes: 900, label: "PC")
      provider_set(member, provider: "psn", minutes: 50, label: "PS5,PS4")

      expect(tally.meter(member.user_id)).to eq(meter(0, 2, 150))
      expect(tally(on: windows).minutes(member.user_id, chrono.game_id)).to eq(900)
      expect(described_class.new([ chrono.game_id ]).meter(member.user_id)).to eq(meter(0, 1, 2300))
    end

    it "leaves out a Provider figure the member kept their own entry over" do
      create(:manual_playtime, user: member, game: chrono, platform: windows, minutes: 500, keeps_over_provider: "steam")
      provider_set(member, provider: "steam", minutes: 900, label: "PC")

      expect(tally(on: windows).minutes(member.user_id, chrono.game_id)).to eq(500)
    end

    it "names the other Platforms a game not completed here was completed on" do
      create(:completion, user: member, game: chrono, platform_id: switch.platform_id)
      create(:completion, user: member, game: chrono, platform_id: windows.platform_id)
      create(:completion, user: member, game: chrono, platform_id: nil)
      create(:completion, user: member, game: secret, platform_id: snes.platform_id)
      create(:completion, user: member, game: secret, platform_id: switch.platform_id)

      expect(tally.completed_elsewhere(member.user_id, chrono.game_id))
        .to eq([ windows.platform_id, switch.platform_id ].sort)
      expect(tally.completed_elsewhere(member.user_id, secret.game_id)).to eq([])
      expect(described_class.new([ chrono.game_id ]).completed_elsewhere(member.user_id, chrono.game_id)).to eq([])
    end

    it "says whether a game is completed on any one Platform, whatever the tally's rule" do
      create(:completion, user: member, game: chrono, platform_id: switch.platform_id)
      create(:completion, user: member, game: secret, platform_id: nil)
      any = described_class.new([ chrono.game_id, secret.game_id ], user_ids: [ member.user_id ])

      expect(any.done_on?(member.user_id, chrono.game_id, switch.platform_id)).to be(true)
      expect(tally.done_on?(member.user_id, chrono.game_id, switch.platform_id)).to be(true)
      expect(any.done_on?(member.user_id, chrono.game_id, snes.platform_id)).to be(false)
      expect(any.done_on?(member.user_id, secret.game_id, snes.platform_id)).to be(false)
    end

    it "counts the member's Completions here with no platform recorded" do
      create(:completion, user: member, game: chrono, platform_id: nil)
      create(:completion, user: member, game: chrono, platform_id: nil, completion_type: "Completionist")
      create(:completion, user: member, game: secret, platform_id: snes.platform_id)
      create(:completion, user: create(:user), game: secret, platform_id: nil)

      expect(tally.without_platform(member.user_id)).to eq(2)
    end

    it "counts the games played here but not completed here: Playtime on the Platform, no counted Completion" do
      create(:manual_playtime, user: member, game: chrono, platform: snes, minutes: 30)
      create(:manual_playtime, user: member, game: secret, platform: snes, minutes: 60)
      create(:completion, user: member, game: secret, platform_id: snes.platform_id)

      expect(tally.played(member.user_id)).to eq(1)
      expect(tally.played(member.user_id, among: [ secret.game_id ])).to eq(0)
      expect(tally(on: switch).played(member.user_id)).to eq(0)
    end

    it "counts a game completed elsewhere but played here as played here" do
      create(:completion, user: member, game: chrono, platform_id: switch.platform_id)
      create(:manual_playtime, user: member, game: chrono, platform: snes, minutes: 30)

      expect(tally.played(member.user_id)).to eq(1)
      expect(tally(on: switch).played(member.user_id)).to eq(0)
    end

    it "says the member's Playtime on any one Platform, whatever the tally's rule" do
      create(:manual_playtime, user: member, game: chrono, platform: snes, minutes: 30)
      create(:manual_playtime, user: member, game: chrono, platform: nil, minutes: 700)
      provider_set(member, provider: "steam", minutes: 900, label: "PC")
      any = described_class.new([ chrono.game_id, secret.game_id ], user_ids: [ member.user_id ])

      expect(any.minutes_on(member.user_id, chrono.game_id, snes.platform_id)).to eq(30)
      expect(any.minutes_on(member.user_id, chrono.game_id, windows.platform_id)).to eq(900)
      expect(any.minutes_on(member.user_id, secret.game_id, snes.platform_id)).to eq(0)
      expect(tally.minutes_on(member.user_id, chrono.game_id, windows.platform_id)).to eq(900)
    end
  end

  describe "the community" do
    let(:ps2) { create(:platform) }
    let(:ps5) { create(:platform) }
    let(:ivo) { create(:user) }
    let(:zed) { create(:user) }
    let(:gone) { create(:user, server_left_at: 1.day.ago) }

    def complete(user, game, on: ps2) = create(:completion, user: user, game: game, platform_id: on&.platform_id)

    def ids = [ chrono.game_id, secret.game_id ]

    it "ranks current members with progress counted here by completed count, then Playtime" do
      complete(member, chrono)
      create(:manual_playtime, user: member, game: chrono, platform: ps2, minutes: 10)
      complete(ivo, chrono)
      complete(ivo, secret)
      complete(zed, chrono)
      create(:manual_playtime, user: zed, game: chrono, platform: ps2, minutes: 40)
      create(:manual_playtime, user: create(:user), game: secret, platform: ps5, minutes: 999)
      complete(create(:user), secret, on: ps5)
      complete(gone, chrono)

      board = described_class.new(ids, platform_id: ps2.platform_id).leaderboard

      expect(board.map { |row| [ row[:user].user_id, row[:meter] ] }).to eq([
        [ ivo.user_id, meter(2, 2, 0) ],
        [ zed.user_id, meter(1, 2, 40) ],
        [ member.user_id, meter(1, 2, 10) ]
      ])
    end

    it "breaks a tie by member id and lists a member with only Playtime" do
      first, second = [ member, ivo ].sort_by(&:user_id)
      [ second, first ].each { |user| complete(user, chrono, on: nil) }
      create(:manual_playtime, user: zed, game: secret, platform: nil, minutes: 5)

      board = described_class.new(ids).leaderboard

      expect(board.map { |row| row[:user].user_id }).to eq([ first.user_id, second.user_id, zed.user_id ])
    end

    it "ranks a leaderboard over some of the games, leaving out the members with no progress among them" do
      complete(member, chrono)
      complete(member, secret)
      complete(ivo, secret)
      create(:manual_playtime, user: ivo, game: secret, platform: ps2, minutes: 30)
      create(:manual_playtime, user: zed, game: secret, platform: ps2, minutes: 5)
      complete(create(:user), chrono)
      create(:manual_playtime, user: create(:user), game: secret, platform: ps5, minutes: 999)
      complete(gone, secret)

      tally = described_class.new(ids, platform_id: ps2.platform_id)
      board = tally.leaderboard(among: [ secret.game_id ])

      expect(board.map { |row| [ row[:user].user_id, row[:meter] ] }).to eq([
        [ ivo.user_id, meter(1, 1, 30) ],
        [ member.user_id, meter(1, 1, 0) ],
        [ zed.user_id, meter(0, 1, 5) ]
      ])
      expect(tally.leaderboard(among: [])).to eq([])
      expect(tally.leaderboard.size).to eq(4)
      expect(tally.game_ids).to eq(ids)
    end

    it "says which current members completed each game, and how many games any of them has" do
      complete(member, chrono)
      complete(ivo, chrono)
      complete(zed, secret, on: ps5)
      complete(gone, secret)

      tally = described_class.new(ids, platform_id: ps2.platform_id)

      expect(tally.completers(chrono.game_id)).to contain_exactly(member.user_id, ivo.user_id)
      expect(tally.completers(secret.game_id)).to eq([])
      expect(tally.club_meter).to eq(done: 1, total: 2)
      expect(described_class.new(ids).club_meter).to eq(done: 2, total: 2)
    end
  end

  describe "queries" do
    let(:ps2) { create(:platform, platform_name: "PlayStation 2") }

    # A Library of `games` games and `members` members, each member with a
    # Completion, Manual Playtime and a Provider figure on every game.
    def library(games:, members:)
      game_ids = GamedbGame.insert_all!(Array.new(games) { |n| { title: "Library Game #{n}" } }, returning: :game_id)
        .rows.flatten
      users = create_list(:user, members)
      users.each do |user|
        account = create(:user_linked_account, user: user, provider: "psn")
        UserGameCompletion.insert_all!(game_ids.each_with_index.map do |game_id, index|
          { user_id: user.user_id, gamedb_game_id: game_id, completion_type: "Main Story",
            platform_id: index.even? ? ps2.platform_id : nil }
        end)
        UserGameManualPlaytime.insert_all!(game_ids.map do |game_id|
          { user_id: user.user_id, gamedb_game_id: game_id, platform_id: ps2.platform_id, minutes: 10 }
        end)
        set = create(:achievement_set, provider: "psn", game_id: game_ids.first, platform_label: "PS2")
        create(:user_achievement_set_progress, linked_account: account, achievement_set: set, playtime_minutes: 5)
      end
      [ game_ids, users ]
    end

    def queries
      count = 0
      callback = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
      count
    end

    def read_everything(game_ids, users)
      tally = described_class.new(game_ids, platform_id: ps2.platform_id)
      tally.leaderboard
      tally.club_meter
      users.each do |user|
        tally.meter(user.user_id, among: game_ids.first(50))
        tally.without_platform(user.user_id)
        game_ids.each do |game_id|
          tally.completers(game_id)
          tally.completed_elsewhere(user.user_id, game_id)
          tally.completion_type(user.user_id, game_id)
        end
      end
    end

    it "stays bounded for a Library of 200 games and 30 members" do
      few = library(games: 2, members: 1)
      small = queries { read_everything(*few) }
      many = library(games: 200, members: 30)
      large = queries { read_everything(*many) }

      expect(large).to eq(small)
      expect(large).to be <= 8
    end
  end
end
