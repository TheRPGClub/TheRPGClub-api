# frozen_string_literal: true

require "rails_helper"

RSpec.describe RpgClubSteamAppGamedbMap do
  it "enqueues a link for the matching Steam set when saved as mapped" do
    set = create(:achievement_set, provider: "steam")

    expect { create(:steam_app_gamedb_map, steam_app_id: set.external_id.to_i, status: "mapped") }
      .to have_enqueued_job(Achievements::LinkSetToGameJob).with(set)
  end

  it "enqueues nothing when saved as skipped" do
    set = create(:achievement_set, provider: "steam")

    expect { create(:steam_app_gamedb_map, steam_app_id: set.external_id.to_i, status: "skipped") }
      .not_to have_enqueued_job(Achievements::LinkSetToGameJob)
  end

  it "raises nothing and enqueues nothing when saved as mapped with no matching set" do
    steam_app_id = SecureRandom.random_number(1_000_000_000)

    expect { create(:steam_app_gamedb_map, steam_app_id: steam_app_id, status: "mapped") }
      .not_to have_enqueued_job(Achievements::LinkSetToGameJob)
  end
end
