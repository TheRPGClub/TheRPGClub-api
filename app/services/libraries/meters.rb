# frozen_string_literal: true

module Libraries
  # Library Progress, one member's side (spec api#539, ticket api#542): how
  # far a member has got through a Platform's or Company's Library
  # (Libraries::Library), counted by Gamedb::ProgressTally. Only the games
  # the Library counts take part: Upcoming games and Add-ons stay out.
  #
  # A Platform counts strictly (only Game Completions and Playtime recorded
  # on it); a Company counts any Game Completion and all Playtime, over the
  # games of its role.
  #
  #   Libraries::Meters.new(library).for(user_id)
  class Meters
    def initialize(library)
      @library = library
    end

    # `{ user_id, kind, id, role, meters: { library, genres, themes },
    # without_platform, games }`. Each meter is `{ done, played, total,
    # playtime_minutes }`, `played` the games with Playtime counted here but
    # no counted Game Completion (genre and theme meters add their `genre_id` or
    # `theme_id` and `name`). `without_platform` counts the member's
    # Completions of these games with no platform recorded, on a Platform
    # only (nil on a Company, where platform doesn't matter). Each game is
    # `{ game_id, title, cover_url, release_year, done, completion_type,
    # playtime_minutes, completed_elsewhere }`, `completed_elsewhere` being
    # `{ platform_id, name, abbreviation }` of the other Platforms the member
    # completed it on when it isn't completed here.
    def for(user_id)
      user_id = user_id.to_s
      tally = Gamedb::ProgressTally.new(@library.game_ids, platform_id: @library.platform_id, user_ids: [ user_id ])
      { user_id: user_id, kind: @library.kind.to_s, id: @library.holder.id, role: @library.role,
        meters: { library: meter(tally, user_id),
                  genres: tag_meters(tally, user_id, GamedbGameGenre, :genre, :genre_id),
                  themes: tag_meters(tally, user_id, GamedbGameTheme, :theme, :theme_id) },
        without_platform: @library.platform? ? tally.without_platform(user_id) : nil,
        games: game_rows(tally, user_id) }
    end

    private

    # `{ done, played, total, playtime_minutes }`: the tally's meter plus
    # the games played but not completed under the page's rule.
    def meter(tally, user_id, among: nil)
      done, total, minutes = tally.meter(user_id, among: among).values_at(:done, :total, :playtime_minutes)
      { done: done, played: tally.played(user_id, among: among), total: total, playtime_minutes: minutes }
    end

    # A meter per genre (or theme) of the games, `{ genre_id, name, done,
    # played, total, playtime_minutes }`: the biggest by game count first, then by
    # name. A game counts in each of its own.
    def tag_meters(tally, user_id, join_model, association, column)
      return [] if tally.game_ids.empty?

      named = join_model.reflect_on_association(association).klass.table_name
      join_model.joins(association).where(game_id: tally.game_ids)
        .pluck("#{named}.#{column}", "#{named}.name", "#{join_model.table_name}.game_id")
        .group_by { |id, name, _game_id| [ id, name ] }
        .map { |(id, name), rows| { column => id, name: name }.merge(meter(tally, user_id, among: rows.map(&:last))) }
        .sort_by { |row| [ -row[:total], row[:name].to_s.downcase, row[column] ] }
    end

    # The games in the Library's order: by date, then the more precise Date
    # Precision, then title (as Libraries::GamesView). Counted games always
    # have a date.
    def game_rows(tally, user_id)
      games = GamedbGame.where(game_id: tally.game_ids).select(:game_id, :title).preload(:images).index_by(&:game_id)
      platforms = platforms_of(tally, user_id)
      entries = tally.game_ids.map { |id| @library.entry(id) }.sort_by do |entry|
        [ entry.date, GamedbRelease.precision_rank(entry.date_precision),
          games.fetch(entry.game_id).title.to_s.downcase, entry.game_id ]
      end
      entries.map do |entry|
        id = entry.game_id
        game = games.fetch(id)
        { game_id: id, title: game.title, cover_url: game.cover_url, release_year: entry.date.year,
          done: tally.done?(user_id, id), completion_type: tally.completion_type(user_id, id),
          playtime_minutes: tally.minutes(user_id, id),
          completed_elsewhere: tally.completed_elsewhere(user_id, id).map { |platform_id| platforms.fetch(platform_id) } }
      end
    end

    # { platform_id => { platform_id, name, abbreviation } } for every
    # Platform the member completed one of the games on.
    def platforms_of(tally, user_id)
      ids = tally.game_ids.flat_map { |id| tally.completed_elsewhere(user_id, id) }.uniq
      return {} if ids.empty?

      GamedbPlatform.where(platform_id: ids).pluck(:platform_id, :platform_name, :platform_abbreviation)
        .to_h { |id, name, abbreviation| [ id, { platform_id: id, name: name, abbreviation: abbreviation } ] }
    end
  end
end
