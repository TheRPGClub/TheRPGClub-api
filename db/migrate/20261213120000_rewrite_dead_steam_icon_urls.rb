# frozen_string_literal: true

# Steam moved Achievement and app art off the
# `steamcommunity/public/images/apps/` path (on `media.steampowered.com`,
# `steamcdn-a.akamaihd.net` and friends, all now 404) to
# `community_assets/images/apps/` on `shared.*.steamstatic.com`, file for
# file. Stored Steam icon URLs from before the move are dead in the
# browser, so rewrite them in place; Steam::Client now stores the live
# form on ingest, and a resync would only heal rows it re-lists.
class RewriteDeadSteamIconUrls < ActiveRecord::Migration[8.1]
  LEGACY = "/steamcommunity/public/images/apps/"
  REPLACEMENT = "https://shared.akamai.steamstatic.com/community_assets/images/apps/"

  def up
    execute <<~SQL
      UPDATE achievements
      SET icon_url = regexp_replace(icon_url, '^https?://[^/]+#{LEGACY}', '#{REPLACEMENT}')
      WHERE icon_url LIKE '%#{LEGACY}%'
    SQL
    execute <<~SQL
      UPDATE achievements
      SET icon_locked_url = regexp_replace(icon_locked_url, '^https?://[^/]+#{LEGACY}', '#{REPLACEMENT}')
      WHERE icon_locked_url LIKE '%#{LEGACY}%'
    SQL
    execute <<~SQL
      UPDATE achievement_sets
      SET icon_url = regexp_replace(icon_url, '^https?://[^/]+#{LEGACY}', '#{REPLACEMENT}')
      WHERE icon_url LIKE '%#{LEGACY}%'
    SQL
  end

  def down
    # Data only: the URLs it replaced are dead, so there is nothing to restore.
  end
end
