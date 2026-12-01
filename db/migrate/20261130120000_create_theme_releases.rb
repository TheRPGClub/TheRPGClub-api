# frozen_string_literal: true

# Theme releases (spec api#530, ticket api#531; docs/adr/0018). The list of
# Themes stays in code (Themes::LIST); whether one is released moves here, one
# row per Released Theme recording who released it ("system" or the staff
# member's Discord user id) and when. Only the latest release is kept:
# unreleasing deletes the row. A row whose key left the code list is ignored.
#
# Seeded from the code list's released markers as they stood when the markers
# were dropped (api#528): Monthly Issue and Frutiger Aero.
class CreateThemeReleases < ActiveRecord::Migration[8.1]
  SEEDED = %w[monthly-issue aero].freeze

  def up
    create_table :theme_releases do |t|
      t.string :theme_key, limit: 64, null: false
      t.string :released_by, limit: 30, null: false
      t.datetime :released_at, null: false
    end

    add_index :theme_releases, :theme_key, unique: true

    execute <<~SQL.squish
      INSERT INTO theme_releases (theme_key, released_by, released_at)
      VALUES #{SEEDED.map { |key| "(#{connection.quote(key)}, 'system', CURRENT_TIMESTAMP)" }.join(', ')}
    SQL
  end

  def down
    drop_table :theme_releases
  end
end
