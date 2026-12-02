# frozen_string_literal: true

module Libraries
  # The /platforms and /companies indexes (spec api#539, ticket api#544):
  # every Platform or Company with at least one game in its Library
  # (Libraries::Entries), with what a tile shows. Built after
  # Franchises::Browse.
  #
  #   browse = Libraries::Browse.platforms(q: "nintendo", letter: "N", sort: "games")
  #   browse = Libraries::Browse.companies(role: "developed", sort: "az")
  #   page = browse.scope            # a relation to paginate
  #   browse.rows(page)              # the tiles
  #   browse.progress(rows, user_id) # the viewer's { done, played, total } per tile
  #
  # Each row: `{ id, name, abbreviation, games_count, upcoming_count,
  # add_ons_count, first_year, latest_year, covers }`, counted as the Games
  # view counts (Libraries::GamesView): `games_count` the games out already,
  # Add-ons aside; `upcoming_count` and `add_ons_count` apart; the years span
  # the counted games only. A Company counts the games of its `role`
  # (Developed by default) and is listed only with one in that role.
  # `abbreviation` is IGDB's short Platform name, null for a Company.
  # `covers` is up to eight `{ game_id, title, cover_url }` of counted games
  # with a cover: the most current members completed first (on a Platform,
  # Completions recorded on it), then newest.
  #
  # A Library holding only Add-ons is not listed; one with only Upcoming
  # games is.
  #
  # Sorts: `az` (name), `games` (most counted games), `year` (earliest first
  # year; a Library with only Upcoming games last). `letter` is A to Z, or
  # `#` for names that don't start with a letter, accents ignored. `q`
  # searches the name, and a Platform's abbreviation too.
  class Browse
    SORTS = %w[az games year].freeze
    LETTERS = Franchises::Browse::LETTERS
    COVERS = 8

    Holder = Data.define(:kind, :model, :id, :name, :abbreviation)
    PLATFORM = Holder.new(kind: :platform, model: GamedbPlatform, id: "platform_id", name: "platform_name",
      abbreviation: "platform_abbreviation")
    COMPANY = Holder.new(kind: :company, model: GamedbCompany, id: "company_id", name: "name", abbreviation: nil)

    COUNTED = "NOT e.add_on AND NOT e.upcoming"

    # A name is filed under its first letter without accents ("Ōkami" under
    # O), as on the /franchises index.
    INITIALS = {
      platform: "upper(left(normalize(left(gamedb_platforms.platform_name, 1), NFD), 1))",
      company: "upper(left(normalize(left(gamedb_companies.name, 1), NFD), 1))"
    }.freeze

    # `q` searches a Platform's abbreviation too ("PS2", "SNES").
    SEARCHES = {
      platform: "gamedb_platforms.platform_name ILIKE :term OR gamedb_platforms.platform_abbreviation ILIKE :term",
      company: "gamedb_companies.name ILIKE :term"
    }.freeze

    def self.platforms(q: nil, letter: nil, sort: nil, today: ClubDay.today)
      new(PLATFORM, q: q, letter: letter, sort: sort, today: today)
    end

    def self.companies(q: nil, letter: nil, sort: nil, role: Entries::DEFAULT_ROLE, today: ClubDay.today)
      raise ArgumentError, "unknown role #{role.inspect}" unless Entries::ROLES.key?(role)

      new(COMPANY, q: q, letter: letter, sort: sort, today: today, role: role)
    end

    def initialize(holder, q:, letter:, sort:, today:, role: nil)
      @holder = holder
      @today = today
      @role = role
      @q = q.to_s.strip
      @letter = letter.presence
      @sort = sort.presence || "az"
    end

    def scope
      relation = @holder.model.joins(stats_sql).select(columns).order(Arel.sql(order))
      relation = search(relation) if @q.present?
      by_letter(relation)
    end

    # The tiles for a page of `scope`.
    def rows(holders)
      covers = covers_for(holders.map { |holder| holder[@holder.id] })
      holders.map do |holder|
        id = holder[@holder.id]
        { id: id, name: holder[@holder.name], abbreviation: @holder.abbreviation && holder[@holder.abbreviation],
          games_count: holder["games_count"], upcoming_count: holder["upcoming_count"],
          add_ons_count: holder["add_ons_count"], first_year: holder["first_year"], latest_year: holder["latest_year"],
          covers: covers.fetch(id, []) }
      end
    end

    # The member's Library Progress on each tile, as Library Progress counts
    # it (Gamedb::ProgressTally): `{ id => { done, played, total } }` over
    # the counted games, `played` those with Playtime but no counted Game
    # Completion. On a Platform only Game Completions and Playtime recorded
    # on it count; on a Company any Game Completion and all Playtime do.
    def progress(ids, user_id)
      return {} if ids.empty?

      games = entries(ids).to_a.select(&:counted?).group_by(&:holder_id)
      tally = Gamedb::ProgressTally.new(games.values.flatten.map(&:game_id), user_ids: [ user_id ])
      ids.index_with do |id|
        held = games.fetch(id, [])
        done, rest = held.partition { |entry| done?(tally, user_id, entry) }
        { done: done.size, played: rest.count { |entry| minutes(tally, user_id, entry).positive? }, total: held.size }
      end
    end

    private

    # The Libraries of `ids` (every Platform or Company when nil).
    def entries(ids)
      return Entries.platforms(ids, today: @today) if @holder.kind == :platform

      Entries.companies(ids, role: @role, today: @today)
    end

    def done?(tally, user_id, entry)
      return tally.done?(user_id, entry.game_id) if @holder.kind == :company

      tally.done_on?(user_id, entry.game_id, entry.holder_id)
    end

    def minutes(tally, user_id, entry)
      return tally.minutes(user_id, entry.game_id) if @holder.kind == :company

      tally.minutes_on(user_id, entry.game_id, entry.holder_id)
    end

    def table = @holder.model.table_name

    def qualified(column) = "#{table}.#{column}"

    def stats_sql
      <<~SQL.squish
        JOIN (
          SELECT e.holder_id,
            COUNT(*) FILTER (WHERE #{COUNTED}) AS games_count,
            COUNT(*) FILTER (WHERE NOT e.add_on AND e.upcoming) AS upcoming_count,
            COUNT(*) FILTER (WHERE e.add_on) AS add_ons_count,
            (MIN(EXTRACT(YEAR FROM e.date)) FILTER (WHERE #{COUNTED}))::int AS first_year,
            (MAX(EXTRACT(YEAR FROM e.date)) FILTER (WHERE #{COUNTED}))::int AS latest_year
          FROM (#{entries(nil).sql}) e
          GROUP BY e.holder_id
          HAVING COUNT(*) FILTER (WHERE NOT e.add_on) > 0
        ) stats ON stats.holder_id = #{qualified(@holder.id)}
      SQL
    end

    def columns
      [ qualified(@holder.id), qualified(@holder.name), (qualified(@holder.abbreviation) if @holder.abbreviation),
        "stats.games_count", "stats.upcoming_count", "stats.add_ons_count", "stats.first_year", "stats.latest_year" ]
        .compact.join(", ")
    end

    def order
      by_name = "LOWER(#{qualified(@holder.name)}) ASC, #{qualified(@holder.id)} ASC"
      case @sort
      when "games" then "stats.games_count DESC, #{by_name}"
      when "year" then "stats.first_year ASC NULLS LAST, #{by_name}"
      else by_name
      end
    end

    def search(relation)
      relation.where(SEARCHES.fetch(@holder.kind), term: "%#{ApplicationRecord.sanitize_sql_like(@q)}%")
    end

    def by_letter(relation)
      return relation if @letter.nil?

      initial = INITIALS.fetch(@holder.kind)
      return relation.where("#{initial} !~ '^[A-Z]'") if @letter == "#"

      relation.where("#{initial} = ?", @letter)
    end

    # Covers rank by how many current members completed the game, counted
    # as Library Progress counts (Gamedb::ProgressTally): on a Platform only
    # Game Completions recorded on it.
    def on_holder_platform = @holder.kind == :platform ? "AND c.platform_id = e.holder_id" : ""

    def covers_for(ids)
      return {} if ids.empty?

      picks = ApplicationRecord.connection.select_rows(ApplicationRecord.sanitize_sql_array([ <<~SQL.squish, COVERS ]))
        WITH e AS (#{entries(ids).sql}),
        completed AS (
          SELECT e.holder_id, e.game_id, COUNT(DISTINCT c.user_id) AS members
          FROM e
          JOIN user_game_completions c ON c.gamedb_game_id = e.game_id #{on_holder_platform}
          JOIN rpg_club_users u ON u.user_id = c.user_id AND u.server_left_at IS NULL
          GROUP BY e.holder_id, e.game_id
        )
        SELECT holder_id, game_id FROM (
          SELECT e.holder_id, e.game_id,
            ROW_NUMBER() OVER (PARTITION BY e.holder_id
              ORDER BY COALESCE(completed.members, 0) DESC, e.date DESC, e.game_id DESC) AS place
          FROM e
          LEFT JOIN completed ON completed.holder_id = e.holder_id AND completed.game_id = e.game_id
          WHERE #{COUNTED}
            AND EXISTS (SELECT 1 FROM gamedb_game_images i WHERE i.game_id = e.game_id AND i.kind = 'cover')
        ) ranked
        WHERE place <= ?
        ORDER BY holder_id, place
      SQL
      game_ids = picks.map { |_holder_id, game_id| Integer(game_id) }.uniq
      titles = GamedbGame.where(game_id: game_ids).pluck(:game_id, :title).to_h
      images = GamedbGameImage.where(game_id: game_ids, kind: "cover").primary_first.group_by(&:game_id)
      picks.group_by { |holder_id, _game_id| Integer(holder_id) }.transform_values do |pairs|
        pairs.map do |_holder_id, game_id|
          id = Integer(game_id)
          { game_id: id, title: titles.fetch(id), cover_url: images[id]&.first&.url }
        end
      end
    end
  end
end
