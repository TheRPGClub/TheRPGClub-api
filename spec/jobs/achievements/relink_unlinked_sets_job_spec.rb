# frozen_string_literal: true

require "rails_helper"

RSpec.describe Achievements::RelinkUnlinkedSetsJob do
  it "links matching unlinked RetroAchievements and Steam sets" do
    title = "Relinked #{SecureRandom.hex(3)}"
    game = create(:game, title: title)
    retro_set = create(:achievement_set, provider: "retroachievements", title: title)
    steam_set = create(:achievement_set, provider: "steam", title: title)

    described_class.perform_now(game)

    expect(retro_set.reload.game_id).to eq(game.game_id)
    expect(steam_set.reload.game_id).to eq(game.game_id)
  end

  it "links a set whose title matches once edition noise is dropped" do
    title = "Relinked Edition #{SecureRandom.hex(3)}"
    game = create(:game, title: title)
    set = create(:achievement_set, provider: "retroachievements", title: "#{title}: Definitive Edition")

    described_class.perform_now(game)

    expect(set.reload.game_id).to eq(game.game_id)
  end

  it "does not link a non-matching unlinked set" do
    game = create(:game, title: "Relinked #{SecureRandom.hex(3)}")
    set = create(:achievement_set, provider: "retroachievements", title: "Other #{SecureRandom.hex(3)}")

    described_class.perform_now(game)

    expect(set.reload.game_id).to be_nil
  end

  it "does not overwrite an already-linked set whose title also matches" do
    title = "Relinked #{SecureRandom.hex(3)}"
    game = create(:game, title: title)
    manual = create(:game, title: "Manually Chosen #{SecureRandom.hex(3)}")
    set = create(:achievement_set, provider: "retroachievements", title: title, game_id: manual.game_id)

    described_class.perform_now(game)

    expect(set.reload.game_id).to eq(manual.game_id)
  end

  it "does not link a Steam set whose map row is skipped even when its title matches" do
    title = "Relinked Skipped #{SecureRandom.hex(3)}"
    game = create(:game, title: title)
    set = create(:achievement_set, provider: "steam", title: title)
    create(:steam_app_gamedb_map, steam_app_id: set.external_id.to_i, status: "skipped")

    described_class.perform_now(game)

    expect(set.reload.game_id).to be_nil
  end
end
