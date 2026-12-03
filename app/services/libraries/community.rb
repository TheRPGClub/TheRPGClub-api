# frozen_string_literal: true

module Libraries
  # Library Progress, the community side (spec api#539, ticket api#543): how
  # far the club has got through a Platform's or Company's Library.
  #
  # The counting is Gamedb::ProgressTally's over the Library's counted games
  # (out already, not Add-ons; a Company's follow its role): strict on a
  # Platform (only Game Completions and Playtime recorded on it), any Game
  # Completion and all Playtime on a Company. Only current members count.
  #
  #   community = Libraries::Community.new(library)
  #   community.as_json   # { club, members, games }
  #   Libraries::Community.new(library, genre_id: 12).as_json   # the same, RPGs only
  #
  # A genre or theme filter (`genre_id:` or `theme_id:`, one at most; the
  # Library Progress tab's genre/theme picker, spec api#539) narrows all
  # three to the counted games that carry it, through GamedbGameGenre or
  # GamedbGameTheme. The tally stays over the whole Library, so the counting
  # is the same; one no counted game carries leaves all three empty.
  #
  # - `club`: `{ done, total }`, the games at least one member has completed.
  # - `members`: `[{ user, meter }]`, every member with a completion or
  #   Playtime counted here, ranked by completed count, then Playtime, then
  #   member id (Gamedb::ProgressTally.rank_key). `user` is the RpgClubUser.
  # - `games`: the wall, every counted game in the Games view's order (date,
  #   the more precise Date Precision, title, id) as `{ game_id, title,
  #   cover_url, date, date_precision, completed_by }`, `completed_by` being
  #   the ids of the members who completed it, in leaderboard order.
  class Community
    def initialize(library, genre_id: nil, theme_id: nil)
      raise ArgumentError, "filter by a genre or a theme, not both" if genre_id && theme_id

      @library = library
      @genre_id = genre_id
      @theme_id = theme_id
    end

    def tally = @tally ||= Gamedb::ProgressTally.new(@library.game_ids, platform_id: @library.platform_id)

    def members = @members ||= tally.leaderboard(among: among)

    def as_json(*)
      { club: tally.club_meter(among: among), members: members, games: games }
    end

    private

    # The counted games carrying the filter's genre or theme, in the tally's
    # order; nil when there is no filter (every counted game).
    def among
      return @among if defined?(@among)

      @among = if @genre_id
        tagged(GamedbGameGenre, genre_id: @genre_id)
      elsif @theme_id
        tagged(GamedbGameTheme, theme_id: @theme_id)
      end
    end

    def tagged(join_model, condition)
      return [] if tally.game_ids.empty?

      found = join_model.where(game_id: tally.game_ids, **condition).pluck(:game_id).to_set
      tally.game_ids.select { |id| found.include?(id) }
    end

    def games
      rank = members.each_with_index.to_h { |row, index| [ row[:user].user_id, index ] }
      ids = among || tally.game_ids
      entries = ids.map { |id| @library.entry(id) }
      found = GamedbGame.where(game_id: ids).select(:game_id, :title).preload(:images).index_by(&:game_id)

      sorted(entries, found).map do |entry|
        game = found.fetch(entry.game_id)
        { game_id: game.game_id, title: game.title, cover_url: game.cover_url,
          date: entry.date&.iso8601, date_precision: entry.date_precision,
          completed_by: tally.completers(game.game_id).sort_by { |user_id| rank.fetch(user_id) } }
      end
    end

    # The Games view's order (Libraries::GamesView): date, then the more
    # precise Date Precision, then title, then id.
    def sorted(entries, games)
      entries.sort_by do |entry|
        game = games.fetch(entry.game_id)
        [ entry.date ? 0 : 1, entry.date || Date.new(0), GamedbRelease.precision_rank(entry.date_precision),
          game.title.to_s.downcase, game.game_id ]
      end
    end
  end
end
