# frozen_string_literal: true

# Prints a read-only snapshot of real GameDB games for the development seed
# (db/seeds/development/games.json). It reads prod and writes nothing: run it
# on the prod machine and decode its output locally.
#
#   script/dev_seed/snapshot.sh   # wraps the fly machine exec + decode
#
# The pick: every GOTM/NR-GOTM winner and nominee, every game of the five
# franchises with the most picked games, a dozen upcoming releases for the
# Release Calendar, then the highest-rated games with a cover up to LIMIT.
# Each game carries its real igdb_id, B2 image object keys (the files stay
# where prod put them), taxonomy, companies, franchises, releases and HLTB
# times; no member data leaves prod.
require "json"
require "zlib"
require "base64"

module DevSeedSnapshot
  LIMIT = 160
  FRANCHISES = 5
  FRANCHISE_GAMES = 25
  UPCOMING = 12

  module_function

  def rows(sql, *binds)
    ActiveRecord::Base.connection.select_all(ActiveRecord::Base.sanitize_sql_array([ sql, *binds ])).to_a
  end

  def ids(sql, *binds) = rows(sql, *binds).map { |row| row.values.first.to_i }

  def with_cover = "EXISTS (SELECT 1 FROM gamedb_game_images i WHERE i.game_id = g.game_id AND i.kind = 'cover')"

  def pick
    picked = ids(<<~SQL)
      SELECT gamedb_game_id FROM gotm_entries WHERE gamedb_game_id IS NOT NULL
      UNION SELECT gamedb_game_id FROM nr_gotm_entries WHERE gamedb_game_id IS NOT NULL
      UNION SELECT gamedb_game_id FROM gotm_nominations WHERE gamedb_game_id IS NOT NULL
      UNION SELECT gamedb_game_id FROM nr_gotm_nominations WHERE gamedb_game_id IS NOT NULL
    SQL

    franchise_ids = ids(<<~SQL, picked)
      SELECT franchise_id FROM gamedb_game_franchises WHERE game_id IN (?)
      GROUP BY franchise_id ORDER BY COUNT(*) DESC, franchise_id LIMIT #{FRANCHISES}
    SQL
    franchise_ids.each do |franchise_id|
      picked |= ids(<<~SQL, franchise_id)
        SELECT g.game_id FROM gamedb_games g
        JOIN gamedb_game_franchises gf ON gf.game_id = g.game_id AND gf.franchise_id = ?
        ORDER BY #{with_cover} DESC, g.total_rating DESC NULLS LAST, g.game_id LIMIT #{FRANCHISE_GAMES}
      SQL
    end

    picked |= ids(<<~SQL)
      SELECT g.game_id FROM gamedb_games g
      JOIN gamedb_releases r ON r.game_id = g.game_id
      WHERE r.release_date > CURRENT_DATE AND #{with_cover}
      GROUP BY g.game_id ORDER BY MIN(r.release_date) LIMIT #{UPCOMING}
    SQL

    room = LIMIT - picked.size
    if room.positive?
      picked |= ids(<<~SQL, picked)
        SELECT g.game_id FROM gamedb_games g
        WHERE #{with_cover} AND g.total_rating IS NOT NULL AND g.game_id NOT IN (?)
        ORDER BY g.total_rating DESC, g.game_id LIMIT #{room}
      SQL
    end
    picked
  end

  def by_game(sql, game_ids)
    rows(sql, game_ids).group_by { |row| row.delete("game_id").to_i }
  end

  def snapshot
    game_ids = pick
    games = rows(<<~SQL, game_ids)
      SELECT g.game_id, g.igdb_id, g.igdb_url, g.title, g.slug, g.description, g.total_rating,
             g.initial_release_date, g.featured_video_url, g.parent_igdb_id, g.parent_game_name,
             g.thumbnail_approved, g.release_announced_at,
             c.igdb_collection_id AS collection_igdb_id, c.name AS collection_name
      FROM gamedb_games g LEFT JOIN gamedb_collections c ON c.collection_id = g.collection_id
      WHERE g.game_id IN (?) ORDER BY g.game_id
    SQL

    images = by_game("SELECT game_id, kind, object_key, position, is_primary FROM gamedb_game_images WHERE game_id IN (?) ORDER BY kind, position", game_ids)
    platforms = by_game(<<~SQL, game_ids)
      SELECT gp.game_id, p.platform_code, p.platform_name, p.platform_abbreviation, p.platform_slug, p.igdb_platform_id
      FROM gamedb_game_platforms gp JOIN gamedb_platforms p ON p.platform_id = gp.platform_id WHERE gp.game_id IN (?)
    SQL
    taxonomy = {
      "genres" => [ "gamedb_game_genres", "gamedb_genres", "genre_id", "igdb_genre_id" ],
      "themes" => [ "gamedb_game_themes", "gamedb_themes", "theme_id", "igdb_theme_id" ],
      "modes" => [ "gamedb_game_modes", "gamedb_game_modes_def", "mode_id", "igdb_game_mode_id" ],
      "perspectives" => [ "gamedb_game_perspectives", "gamedb_perspectives", "perspective_id", "igdb_perspective_id" ],
      "engines" => [ "gamedb_game_engines", "gamedb_engines", "engine_id", "igdb_engine_id" ]
    }.transform_values do |(join, table, key, igdb_key)|
      by_game("SELECT j.game_id, t.#{igdb_key} AS igdb_id, t.name FROM #{join} j JOIN #{table} t ON t.#{key} = j.#{key} WHERE j.game_id IN (?)", game_ids)
    end
    companies = by_game(<<~SQL, game_ids)
      SELECT gc.game_id, c.igdb_company_id AS igdb_id, c.name, gc.role
      FROM gamedb_game_companies gc JOIN gamedb_companies c ON c.company_id = gc.company_id WHERE gc.game_id IN (?)
    SQL
    franchises = by_game(<<~SQL, game_ids)
      SELECT gf.game_id, f.igdb_franchise_id AS igdb_id, f.name, gf.source, gf.mainline
      FROM gamedb_game_franchises gf JOIN gamedb_franchises f ON f.franchise_id = gf.franchise_id
      WHERE gf.game_id IN (?) AND f.merged_into_id IS NULL
    SQL
    releases = by_game(<<~SQL, game_ids)
      SELECT r.game_id, p.platform_code, p.platform_name, p.platform_abbreviation, p.platform_slug,
             p.igdb_platform_id, rg.region_code, rg.region_name, rg.igdb_region_id,
             r.format, r.release_date, r.date_precision, r.source, r.notes
      FROM gamedb_releases r JOIN gamedb_platforms p ON p.platform_id = r.platform_id
      JOIN gamedb_regions rg ON rg.region_id = r.region_id WHERE r.game_id IN (?)
    SQL
    hltb = by_game(<<~SQL, game_ids)
      SELECT gamedb_game_id AS game_id, hltb_name, hltb_url, hltb_image_url, main, main_sides, completionist,
             single_player, co_op, vs
      FROM rpg_club_hltb_cache WHERE gamedb_game_id IN (?)
    SQL

    games.map do |game|
      id = game.delete("game_id").to_i
      game.merge(
        "images" => images.fetch(id, []),
        "platforms" => platforms.fetch(id, []),
        "companies" => companies.fetch(id, []),
        "franchises" => franchises.fetch(id, []),
        "releases" => releases.fetch(id, []),
        "hltb" => hltb.fetch(id, []).first
      ).merge(taxonomy.transform_values { |values| values.fetch(id, []) })
    end
  end
end

payload = JSON.generate({ "taken_at" => Time.current.utc.iso8601, "games" => DevSeedSnapshot.snapshot })
puts "---SNAPSHOT-BEGIN---"
puts Base64.strict_encode64(Zlib::Deflate.deflate(payload, Zlib::BEST_COMPRESSION))
puts "---SNAPSHOT-END---"
