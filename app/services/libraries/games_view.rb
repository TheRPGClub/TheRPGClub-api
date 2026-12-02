# frozen_string_literal: true

module Libraries
  # A Library's Games view (spec api#539, ticket api#541): the head, the
  # games in date order, then the Upcoming group.
  #
  # The head: `kind` (`platform` or `company`), `id`, `name`, `role` (the
  # Company role switch; null on a Platform), `games_count` (the games
  # counted: out already, not Add-ons), `upcoming_count`, `add_ons_count`,
  # and `first_year` / `latest_year` over the counted games (null when none).
  #
  # `games` and `upcoming` hold each game as `{ game_id, title, cover_url,
  # date, date_precision, genres, themes, add_ons }`, oldest first (by date,
  # then the more precise Date Precision, then title); `upcoming` ends with
  # the TBA games. `date` is the first day of a vague Date Precision's
  # period, and null for TBA. `genres` are `{ genre_id, name }` and `themes`
  # `{ theme_id, name }`, by name.
  #
  # Add-ons are nested under their parent game's `add_ons` when the parent
  # is in this Library, each with its own date and an `upcoming` mark, and
  # never counted. An Add-on whose parent isn't in this Library goes in
  # `other_add_ons`, with `parent_game_name`.
  class GamesView
    GAME_COLUMNS = %i[game_id igdb_id title parent_igdb_id parent_game_name].freeze

    def initialize(library)
      @library = library
    end

    def as_json(*)
      entries = @library.entries
      games = GamedbGame.where(game_id: entries.map(&:game_id)).select(*GAME_COLUMNS).preload(:images).index_by(&:game_id)
      @genres = names(GamedbGameGenre, :genre, :genre_id, games.keys)
      @themes = names(GamedbGameTheme, :theme, :theme_id, games.keys)
      @games = games

      add_ons, full = sorted(entries).partition(&:add_on)
      nested, other_add_ons = nest(add_ons, full)
      released, upcoming = full.partition { |entry| !entry.upcoming }

      head(released, upcoming, add_ons).merge(
        games: released.map { |entry| row(entry).merge(add_ons: nested.fetch(entry.game_id, [])) },
        upcoming: upcoming.map { |entry| row(entry).merge(add_ons: nested.fetch(entry.game_id, [])) },
        other_add_ons: other_add_ons.map { |entry| add_on_row(entry).merge(parent_game_name: game(entry).parent_game_name) }
      )
    end

    private

    def head(released, upcoming, add_ons)
      holder = @library.holder
      years = released.map { |entry| entry.date.year }
      { kind: @library.kind.to_s, id: holder.id,
        name: @library.platform? ? holder.platform_name : holder.name,
        role: @library.role,
        games_count: released.size, upcoming_count: upcoming.size, add_ons_count: add_ons.size,
        first_year: years.min, latest_year: years.max }
    end

    # [{ parent game id => [add-on rows] }, the Add-ons whose parent isn't
    # in this Library].
    def nest(add_ons, full)
      parents = full.to_h { |entry| [ game(entry).igdb_id, entry.game_id ] }.except(nil)
      placed, other = add_ons.partition { |entry| parents.key?(game(entry).parent_igdb_id) }
      [ placed.group_by { |entry| parents.fetch(game(entry).parent_igdb_id) }
              .transform_values { |group| group.map { |entry| add_on_row(entry) } },
        other ]
    end

    def row(entry)
      game = game(entry)
      { game_id: game.game_id, title: game.title, cover_url: game.cover_url,
        date: entry.date&.iso8601, date_precision: entry.date_precision,
        genres: @genres.fetch(game.game_id, []).map { |id, name| { genre_id: id, name: name } },
        themes: @themes.fetch(game.game_id, []).map { |id, name| { theme_id: id, name: name } } }
    end

    def add_on_row(entry) = row(entry).merge(upcoming: entry.upcoming)

    def game(entry) = @games.fetch(entry.game_id)

    # { game id => [[id, name]] } by name, through a game's join table.
    def names(join_model, association, column, game_ids)
      named = join_model.reflect_on_association(association).klass.table_name
      join_model.joins(association).where(game_id: game_ids).order("#{named}.name")
        .pluck("#{join_model.table_name}.game_id", "#{named}.#{column}", "#{named}.name")
        .group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
    end

    def sorted(entries)
      entries.sort_by do |entry|
        game = @games.fetch(entry.game_id)
        [ entry.date ? 0 : 1, entry.date || Date.new(0), GamedbRelease.precision_rank(entry.date_precision),
          game.title.to_s.downcase, game.game_id ]
      end
    end
  end
end
