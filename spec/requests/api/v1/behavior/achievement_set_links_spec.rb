# frozen_string_literal: true

require "rails_helper"

# Manual GameDB link fixes for Achievement Sets: PATCH
# /api/v1/achievement_sets/:id is admin-only (not the service, not members),
# and GET /api/v1/achievement_sets/search finds unlinked sets for that fix.
RSpec.describe "api/v1/achievement_sets PATCH behavior", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:set) { create(:achievement_set, provider: "psn", title: "Ghost of Tsushima") }
  let(:game) { create(:game) }

  def patch_link(game_id, headers)
    patch "/api/v1/achievement_sets/#{set.id}", params: { data: { game_id: game_id } }, headers: headers, as: :json
  end

  it "lets an admin link a set to a GameDB game" do
    expect { patch_link(game.game_id, auth_headers_for(admin)) }.not_to change { RpgClubSteamAppGamedbMap.count }

    expect(response).to have_http_status(:ok)
    expect(json.fetch("data")).to include("id" => set.id, "provider" => "psn", "game_id" => game.game_id)
    expect(set.reload.game_id).to eq(game.game_id)
  end

  it "lets a dev relink an already linked set" do
    set.update!(game_id: create(:game).game_id)

    patch_link(game.game_id, auth_headers_for(create(:user), is_dev: true))

    expect(response).to have_http_status(:ok)
    expect(set.reload.game_id).to eq(game.game_id)
  end

  it "lets an admin unlink a set with a null game_id" do
    set.update!(game_id: game.game_id)

    patch_link(nil, auth_headers_for(admin))

    expect(response).to have_http_status(:ok)
    expect(set.reload.game_id).to be_nil
  end

  it "rejects an unknown GameDB game with 422" do
    patch_link(2_000_000_000, auth_headers_for(admin))

    expect(response).to have_http_status(:unprocessable_entity)
    expect(set.reload.game_id).to be_nil
  end

  it "requires game_id in the body" do
    patch "/api/v1/achievement_sets/#{set.id}", params: { data: { title: "x" } },
      headers: auth_headers_for(admin), as: :json

    expect(response).to have_http_status(:bad_request)
  end

  it "404s for an unknown set" do
    patch "/api/v1/achievement_sets/0", params: { data: { game_id: game.game_id } },
      headers: auth_headers_for(admin), as: :json

    expect(response).to have_http_status(:not_found)
  end

  it "forbids a regular member" do
    patch_link(game.game_id, auth_headers_for(create(:user)))

    expect(response).to have_http_status(:forbidden)
    expect(set.reload.game_id).to be_nil
  end

  it "forbids the service principal" do
    patch_link(game.game_id, service_headers)

    expect(response).to have_http_status(:forbidden)
    expect(set.reload.game_id).to be_nil
  end

  it "requires authentication" do
    patch_link(game.game_id, {})

    expect(response).to have_http_status(:unauthorized)
  end

  context "with a Steam set" do
    let(:steam_app_id) { SecureRandom.random_number(1_000_000_000) }
    let(:set) { create(:achievement_set, provider: "steam", external_id: steam_app_id.to_s, title: "Steam Game") }

    def steam_map
      RpgClubSteamAppGamedbMap.find_by(steam_app_id: set.external_id.to_i)
    end

    it "records a mapped steam map row when an admin links a Steam set" do
      patch_link(game.game_id, auth_headers_for(admin))

      expect(response).to have_http_status(:ok)
      expect(set.reload.game_id).to eq(game.game_id)
      expect(steam_map).to have_attributes(status: "mapped", gamedb_game_id: game.game_id)
    end

    it "records a skipped steam map row when an admin unlinks a Steam set" do
      set.update!(game_id: game.game_id)

      patch_link(nil, auth_headers_for(admin))

      expect(response).to have_http_status(:ok)
      expect(set.reload.game_id).to be_nil
      expect(steam_map).to have_attributes(status: "skipped", gamedb_game_id: nil)
    end

    it "updates the steam map row when an admin relinks a Steam set to another game" do
      other_game = create(:game)
      set.update!(game_id: other_game.game_id)
      create(:steam_app_gamedb_map, steam_app_id: set.external_id.to_i, gamedb_game_id: other_game.game_id, status: "mapped")

      patch_link(game.game_id, auth_headers_for(admin))

      expect(response).to have_http_status(:ok)
      expect(set.reload.game_id).to eq(game.game_id)
      expect(steam_map).to have_attributes(status: "mapped", gamedb_game_id: game.game_id)
    end

    it "writes no steam map row when the game is unknown" do
      patch_link(2_000_000_000, auth_headers_for(admin))

      expect(response).to have_http_status(:unprocessable_entity)
      expect(set.reload.game_id).to be_nil
      expect(steam_map).to be_nil
    end
  end
end

RSpec.describe "api/v1/achievement_sets search behavior", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:set) { create(:achievement_set, provider: "psn", title: "Ghost of Tsushima") }

  def search(q, headers)
    get "/api/v1/achievement_sets/search", params: { q: q }, headers: headers
  end

  it "lets an admin find unlinked sets by title fragment" do
    matching = set
    linked = create(:achievement_set, title: "Ghost of Tsushima: Director's Cut", game_id: create(:game).game_id)
    create(:achievement_set, title: "Hades")

    search("gHoSt Of", auth_headers_for(admin))

    expect(response).to have_http_status(:ok)
    expect(json.fetch("data")).to contain_exactly(
      include("id" => matching.id, "provider" => "psn", "title" => "Ghost of Tsushima", "game_id" => nil)
    )
    expect(json.fetch("data").map { |row| row.fetch("id") }).not_to include(linked.id)
  end

  it "returns an empty list for a blank query" do
    search("  ", auth_headers_for(admin))

    expect(response).to have_http_status(:ok)
    expect(json.fetch("data")).to eq([])
  end

  it "forbids a regular member" do
    search("Ghost", auth_headers_for(create(:user)))

    expect(response).to have_http_status(:forbidden)
  end

  it "forbids the service principal" do
    search("Ghost", service_headers)

    expect(response).to have_http_status(:forbidden)
  end

  it "requires authentication" do
    search("Ghost", {})

    expect(response).to have_http_status(:unauthorized)
  end
end
