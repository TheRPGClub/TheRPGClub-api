# frozen_string_literal: true

# Real games from prod GameDB (games.json, refreshed by
# script/dev_seed/snapshot.sh). Covers and art are the B2 objects prod
# already holds, so they load with the local BACKBLAZE_PUBLIC_BASE_URL.
# Lookup rows (platforms, genres, companies...) are matched on their igdb id
# or code, so re-running updates in place.
puts "Seeding #{DevSeed.snapshot.size} real games..."

if GamedbGame.where("igdb_id < 0").exists?
  abort <<~MSG
    This database still holds the old made-up seed games (negative igdb ids).
    Rebuild it from scratch instead: bin/rails db:seed:replant
  MSG
end

lookup = lambda do |model, key, attributes, cache|
  cache[[ model, attributes.fetch(key) ]] ||= begin
    record = model.find_or_initialize_by(key => attributes.fetch(key))
    record.update!(attributes)
    record
  end
end
cache = {}

taxonomy = {
  "genres" => [ GamedbGenre, :igdb_genre_id, GamedbGameGenre, :genre ],
  "themes" => [ GamedbTheme, :igdb_theme_id, GamedbGameTheme, :theme ],
  "modes" => [ GamedbGameModeDef, :igdb_game_mode_id, GamedbGameMode, :mode ],
  "perspectives" => [ GamedbPerspective, :igdb_perspective_id, GamedbGamePerspective, :perspective ],
  "engines" => [ GamedbEngine, :igdb_engine_id, GamedbGameEngine, :engine ]
}

ApplicationRecord.transaction do
  DevSeed.snapshot.each do |data|
    collection = if data["collection_igdb_id"]
      lookup.call(GamedbCollection, :igdb_collection_id,
        { igdb_collection_id: data["collection_igdb_id"], name: data["collection_name"] }, cache)
    end

    game = GamedbGame.find_or_initialize_by(igdb_id: data.fetch("igdb_id"))
    game.update!(
      data.slice(*%w[igdb_url title slug description total_rating initial_release_date featured_video_url
                     parent_igdb_id parent_game_name thumbnail_approved release_announced_at])
        .merge("collection_id" => collection&.collection_id)
    )

    data.fetch("images").each do |image|
      record = GamedbGameImage.find_or_initialize_by(object_key: image.fetch("object_key"))
      record.update!(image.slice("kind", "position", "is_primary").merge("game_id" => game.game_id))
    end

    data.fetch("platforms").each do |platform|
      record = lookup.call(GamedbPlatform, :platform_code, platform.symbolize_keys, cache)
      GamedbGamePlatform.find_or_create_by!(game_id: game.game_id, platform_id: record.platform_id)
    end

    taxonomy.each do |key, (model, igdb_key, join, association)|
      data.fetch(key).each do |row|
        record = lookup.call(model, igdb_key, { igdb_key => row.fetch("igdb_id"), name: row.fetch("name") }, cache)
        join.find_or_create_by!(association => record, game: game)
      end
    end

    data.fetch("companies").each do |row|
      company = lookup.call(GamedbCompany, :igdb_company_id,
        { igdb_company_id: row.fetch("igdb_id"), name: row.fetch("name") }, cache)
      GamedbGameCompany.find_or_create_by!(game: game, company: company, role: row.fetch("role"))
    end

    data.fetch("franchises").each do |row|
      franchise = if row["igdb_id"]
        lookup.call(GamedbFranchise, :igdb_franchise_id,
          { igdb_franchise_id: row.fetch("igdb_id"), name: row.fetch("name") }, cache)
      else
        cache[[ GamedbFranchise, row.fetch("name") ]] ||= GamedbFranchise.find_or_create_by!(name: row.fetch("name"))
      end
      GamedbGameFranchise.find_or_initialize_by(game_id: game.game_id, franchise_id: franchise.franchise_id)
        .update!(source: row.fetch("source"), mainline: row.fetch("mainline"))
    end

    data.fetch("releases").each do |row|
      region = lookup.call(GamedbRegion, :region_code,
        { region_code: row.fetch("region_code"), region_name: row.fetch("region_name"),
          igdb_region_id: row["igdb_region_id"] }, cache)
      platform = lookup.call(GamedbPlatform, :platform_code,
        row.slice(*%w[platform_code platform_name platform_abbreviation platform_slug igdb_platform_id]).symbolize_keys, cache)
      GamedbRelease.find_or_initialize_by(
        game: game, platform: platform, region: region, format: row["format"], release_date: row["release_date"]
      ).update!(row.slice("date_precision", "source", "notes"))
    end

    if (hltb = data["hltb"])
      RpgClubHltbCache.find_or_initialize_by(gamedb_game_id: game.game_id).update!(hltb)
    end
  end
end

DevSeed.reset!
puts "  #{GamedbGame.count} games, #{GamedbGameImage.where(kind: 'cover').count} covers, " \
     "#{GamedbFranchise.count} franchises, #{GamedbRelease.count} releases"
