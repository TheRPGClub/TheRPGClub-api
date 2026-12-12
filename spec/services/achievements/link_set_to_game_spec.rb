# frozen_string_literal: true

require "rails_helper"

RSpec.describe Achievements::LinkSetToGame do
  describe ".call" do
    it "links a Steam Achievement Set through the Steam app map" do
      game = create(:game, title: "Hades")
      set = create(:achievement_set, provider: "steam", external_id: "1145360", title: "Unrelated Steam Title")
      create(:steam_app_gamedb_map, steam_app_id: 1_145_360, gamedb_game_id: game.game_id, status: "mapped")

      described_class.call(set)

      expect(set.reload.game_id).to eq(game.game_id)
    end

    it "links a RetroAchievements set to the single exact GameDB title match" do
      title = "Chrono Trigger #{SecureRandom.hex(3)}"
      game = create(:game, title: title)
      create(:game, title: "#{title}: Director's Commentary")
      set = create(:achievement_set, provider: "retroachievements", external_id: "319", title: title)

      described_class.call(set)

      expect(set.reload.game_id).to eq(game.game_id)
    end
    it "links a PSN set through its title without edition noise" do
      title = "Sleeping Dogs #{SecureRandom.hex(3)}"
      game = create(:game, title: title)
      set = create(:achievement_set, provider: "psn", external_id: "NPWR0#{SecureRandom.hex(3)}",
        title: "#{title}™: Definitive Edition")

      described_class.call(set)

      expect(set.reload.game_id).to eq(game.game_id)
    end

    it "leaves an ambiguous title match unlinked" do
      title = "Doom #{SecureRandom.hex(3)}"
      create(:game, title: title)
      create(:game, title: "#{title} (2016)")
      set = create(:achievement_set, provider: "retroachievements", external_id: "1", title: title)

      described_class.call(set)

      expect(set.reload.game_id).to be_nil
    end

    it "leaves a set with no GameDB match unlinked" do
      set = create(:achievement_set, provider: "psn", title: "No Such Game #{SecureRandom.hex(6)}")

      described_class.call(set)

      expect(set.reload.game_id).to be_nil
    end

    it "never overwrites an existing link" do
      title = "Okami #{SecureRandom.hex(3)}"
      create(:game, title: title)
      manual = create(:game, title: "Manually Chosen #{SecureRandom.hex(3)}")
      set = create(:achievement_set, provider: "psn", title: title, game_id: manual.game_id)

      described_class.call(set)

      expect(set.reload.game_id).to eq(manual.game_id)
    end

    it "keeps a Steam set unlinked when the Steam app map says skipped" do
      title = "Portal #{SecureRandom.hex(3)}"
      create(:game, title: title)
      set = create(:achievement_set, provider: "steam", external_id: "400", title: title)
      create(:steam_app_gamedb_map, steam_app_id: 400, status: "skipped")

      described_class.call(set)

      expect(set.reload.game_id).to be_nil
    end

    it "ignores a Steam app map row whose GameDB game is gone" do
      set = create(:achievement_set, provider: "steam", title: "No Such Game #{SecureRandom.hex(6)}")
      create(:steam_app_gamedb_map, steam_app_id: set.external_id.to_i, gamedb_game_id: 2_000_000_000, status: "mapped")

      expect { described_class.call(set) }.not_to raise_error
      expect(set.reload.game_id).to be_nil
    end

    it "falls back to title matching for a Steam app with no map row" do
      title = "Celeste #{SecureRandom.hex(3)}"
      game = create(:game, title: title)
      set = create(:achievement_set, provider: "steam", title: title)

      described_class.call(set)

      expect(set.reload.game_id).to eq(game.game_id)
    end

    it "auto-creates the GameDB game from IGDB when a Steam set has no map row and no title match" do
      title = "Auto Created #{SecureRandom.hex(3)}"
      steam_app_id = SecureRandom.random_number(1_000_000_000)
      igdb_id = SecureRandom.random_number(1_000_000_000)
      game = create(:game, title: "Imported Game #{SecureRandom.hex(3)}", igdb_id: igdb_id)
      set = create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_return([ { igdb_id: igdb_id, name: title, already_imported: false } ])
      game_resolver = instance_double(Imports::IgdbGameResolver)
      allow(game_resolver).to receive(:resolve).with(igdb_id)
        .and_return(Imports::IgdbGameResolver::Result.new(game: game, created: true, error: nil))

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to eq(game.game_id)
      map = RpgClubSteamAppGamedbMap.find_by(steam_app_id: steam_app_id)
      expect(map).to have_attributes(gamedb_game_id: game.game_id, status: "mapped")
    end

    it "links the already-imported IGDB game without importing" do
      title = "Already Imported #{SecureRandom.hex(3)}"
      steam_app_id = SecureRandom.random_number(1_000_000_000)
      igdb_id = SecureRandom.random_number(1_000_000_000)
      game = create(:game, title: "Existing Game #{SecureRandom.hex(3)}", igdb_id: igdb_id)
      set = create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_return([ { igdb_id: igdb_id, name: title, already_imported: true } ])
      game_resolver = instance_double(Imports::IgdbGameResolver)
      expect(game_resolver).not_to receive(:resolve)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to eq(game.game_id)
      expect(RpgClubSteamAppGamedbMap.find_by(steam_app_id: steam_app_id)).to be_nil
    end

    it "leaves a Steam set unlinked when two IGDB hits exactly match" do
      title = "Ambiguous #{SecureRandom.hex(3)}"
      steam_app_id = SecureRandom.random_number(1_000_000_000)
      igdb_id = SecureRandom.random_number(1_000_000_000)
      set = create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_return([
          { igdb_id: igdb_id, name: title, already_imported: false },
          { igdb_id: igdb_id + 1, name: title, already_imported: false }
        ])
      game_resolver = instance_double(Imports::IgdbGameResolver)
      expect(game_resolver).not_to receive(:resolve)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to be_nil
      expect(RpgClubSteamAppGamedbMap.find_by(steam_app_id: steam_app_id)).to be_nil
    end

    it "leaves a Steam set unlinked when the only IGDB hit is not an exact title match" do
      title = "Fuzzy Only #{SecureRandom.hex(3)}"
      igdb_id = SecureRandom.random_number(1_000_000_000)
      set = create(:achievement_set, provider: "steam", title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_return([ { igdb_id: igdb_id, name: "Different Game #{SecureRandom.hex(3)}", already_imported: false } ])
      game_resolver = instance_double(Imports::IgdbGameResolver)
      expect(game_resolver).not_to receive(:resolve)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to be_nil
    end

    it "leaves a Steam set unlinked and writes no map row when the resolver errors" do
      title = "Resolver Error #{SecureRandom.hex(3)}"
      steam_app_id = SecureRandom.random_number(1_000_000_000)
      igdb_id = SecureRandom.random_number(1_000_000_000)
      set = create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_return([ { igdb_id: igdb_id, name: title, already_imported: false } ])
      game_resolver = instance_double(Imports::IgdbGameResolver)
      allow(game_resolver).to receive(:resolve).with(igdb_id)
        .and_return(Imports::IgdbGameResolver::Result.new(game: nil, created: false, error: "igdb_request_failed"))

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to be_nil
      expect(RpgClubSteamAppGamedbMap.find_by(steam_app_id: steam_app_id)).to be_nil
    end

    it "does not search IGDB when the steam map says skipped" do
      title = "Skipped #{SecureRandom.hex(3)}"
      steam_app_id = SecureRandom.random_number(1_000_000_000)
      create(:game, title: title)
      set = create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: title)
      create(:steam_app_gamedb_map, steam_app_id: steam_app_id, status: "skipped")
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      expect(candidate_search).not_to receive(:search)
      game_resolver = instance_double(Imports::IgdbGameResolver)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to be_nil
    end

    it "does not search IGDB for a RetroAchievements set with no title match" do
      set = create(:achievement_set, provider: "retroachievements", title: "Retro #{SecureRandom.hex(3)}")
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      expect(candidate_search).not_to receive(:search)
      game_resolver = instance_double(Imports::IgdbGameResolver)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver)

      expect(set.reload.game_id).to be_nil
    end

    it "links by title without searching IGDB when auto_create_igdb is false" do
      title = "Title Only #{SecureRandom.hex(3)}"
      game = create(:game, title: title)
      set = create(:achievement_set, provider: "steam", title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      expect(candidate_search).not_to receive(:search)
      game_resolver = instance_double(Imports::IgdbGameResolver)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver, auto_create_igdb: false)

      expect(set.reload.game_id).to eq(game.game_id)
    end

    it "leaves the set unlinked without searching IGDB when auto_create_igdb is false and nothing title-matches" do
      title = "No Title Match #{SecureRandom.hex(3)}"
      set = create(:achievement_set, provider: "steam", title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      expect(candidate_search).not_to receive(:search)
      game_resolver = instance_double(Imports::IgdbGameResolver)

      described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver, auto_create_igdb: false)

      expect(set.reload.game_id).to be_nil
    end

    it "leaves the set unlinked without raising when IGDB search raises RequestError" do
      title = "Search Fails #{SecureRandom.hex(3)}"
      set = create(:achievement_set, provider: "steam", title: title)
      candidate_search = instance_double(Imports::IgdbCandidateSearch)
      allow(candidate_search).to receive(:search).with(title)
        .and_raise(Igdb::Client::RequestError, "boom")
      game_resolver = instance_double(Imports::IgdbGameResolver)

      expect { described_class.call(set, candidate_search: candidate_search, game_resolver: game_resolver) }
        .not_to raise_error
      expect(set.reload.game_id).to be_nil
    end
  end

  describe ".link_unlinked" do
    it "relinks only unlinked sets and returns how many it linked" do
      title = "Ico #{SecureRandom.hex(3)}"
      game = create(:game, title: title)
      unlinked = create(:achievement_set, provider: "psn", title: title)
      manual = create(:game, title: "Manually Chosen #{SecureRandom.hex(3)}")
      linked = create(:achievement_set, provider: "psn", title: title, game_id: manual.game_id)
      create(:achievement_set, provider: "psn", title: "No Such Game #{SecureRandom.hex(6)}")

      expect(described_class.link_unlinked).to eq(1)
      expect(unlinked.reload.game_id).to eq(game.game_id)
      expect(linked.reload.game_id).to eq(manual.game_id)
    end
  end
end
