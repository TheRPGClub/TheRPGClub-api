# frozen_string_literal: true

module Libraries
  # Which GameDB games are in the Libraries (GLOSSARY.md "Library") of some
  # Platforms or Companies, with each game's date there, in one query. The
  # one place that decides the game set, the date, Upcoming and the Company
  # role, for the Games view (Libraries::GamesView), Library Progress and the
  # /platforms and /companies indexes.
  #
  #   Libraries::Entries.platforms([ ps2.platform_id ]).to_a
  #   Libraries::Entries.companies(nil, role: "developed").sql  # every Company
  #
  # A Platform holds every game linked to it or with a Release on it. A
  # game's date there is its earliest dated Release on that Platform across
  # regions; a game whose Releases there are all TBA is TBA (it isn't out
  # there yet), and one with no Release there falls back to its first release
  # date anywhere. A Company holds the games it is linked to in the role's
  # roles: `all` (each game once), `developed` or `published`. A game's date
  # there is its first release date anywhere.
  #
  # The first release date anywhere is the game's earliest dated Release on
  # any Platform and region, else its IGDB first release date (a `day`),
  # else TBA.
  #
  # "Earliest" goes by the end of each Release's period (PERIOD_ENDS_SQL),
  # not its stored first day, so a vague Release never beats a precise one
  # inside its period: JP `year` 2026 and NA `day` 2026-03-05 date the game
  # 2026-03-05. On one period end the more precise Release wins.
  #
  # An entry is `upcoming` when its date is TBA or its period (a vague Date
  # Precision covers a month, quarter or year) ends after `today`. An entry
  # is an `add_on` when the game is an Add-on. Only entries neither upcoming
  # nor Add-ons count toward a Library (Entry#counted?).
  class Entries
    Entry = Data.define(:holder_id, :game_id, :date, :date_precision, :add_on, :upcoming) do
      def counted? = !add_on && !upcoming
    end

    ROLES = {
      "all" => %w[Developer Publisher],
      "developed" => %w[Developer],
      "published" => %w[Publisher]
    }.freeze
    DEFAULT_ROLE = "developed"

    PRECISION_RANK_SQL = <<~SQL.squish.freeze
      CASE r.date_precision
        #{GamedbRelease::DATE_PRECISIONS.each_with_index.map { |precision, rank| "WHEN '#{precision}' THEN #{rank}" }.join(' ')}
      END
    SQL

    # The last day of a Release's period (`r`), which "earliest" orders by.
    PERIOD_ENDS_SQL = GamedbRelease.period_ends_on_sql("r").freeze

    # `ids` nil: every Platform.
    def self.platforms(ids, today: ClubDay.today)
      new(:platform, ids, today: today)
    end

    # `ids` nil: every Company. `role` is a ROLES key.
    def self.companies(ids, role: DEFAULT_ROLE, today: ClubDay.today)
      raise ArgumentError, "unknown role #{role.inspect}" unless ROLES.key?(role)

      new(:company, ids, today: today, role: role)
    end

    attr_reader :kind, :role

    def initialize(kind, ids, today:, role: nil)
      @kind = kind
      @ids = ids&.map { |id| Integer(id) }
      @today = today
      @role = role
    end

    # A SELECT of `holder_id, game_id, date, date_precision, add_on, upcoming`,
    # one row per game in each Library, to read or to join.
    def sql
      ApplicationRecord.sanitize_sql_array([ <<~SQL.squish, { ids: @ids, roles: ROLES[@role], today: @today } ])
        WITH links AS (#{links_sql}),
        first_release AS (#{first_release_sql}),
        dated AS (#{dated_sql})
        SELECT d.holder_id, d.game_id, d.release_date AS date, d.date_precision,
          (g.parent_igdb_id IS NOT NULL) AS add_on,
          (d.release_date IS NULL OR #{GamedbRelease.period_ends_on_sql('d')} > :today) AS upcoming
        FROM dated d
        JOIN gamedb_games g ON g.game_id = d.game_id
      SQL
    end

    def to_a
      ApplicationRecord.connection.select_rows(sql).map do |holder_id, game_id, date, precision, add_on, upcoming|
        Entry.new(holder_id: Integer(holder_id), game_id: Integer(game_id), date: date && Date.parse(date.to_s),
          date_precision: precision, add_on: ActiveModel::Type::Boolean.new.cast(add_on),
          upcoming: ActiveModel::Type::Boolean.new.cast(upcoming))
      end
    end

    private

    def links_sql
      return company_links_sql if kind == :company

      platforms = @ids ? "WHERE platform_id IN (:ids)" : ""
      <<~SQL.squish
        SELECT platform_id AS holder_id, game_id FROM gamedb_game_platforms #{platforms}
        UNION
        SELECT platform_id AS holder_id, game_id FROM gamedb_releases #{platforms}
      SQL
    end

    def company_links_sql
      companies = @ids ? "AND company_id IN (:ids)" : ""
      "SELECT DISTINCT company_id AS holder_id, game_id FROM gamedb_game_companies WHERE role IN (:roles) #{companies}"
    end

    def first_release_sql
      <<~SQL.squish
        SELECT g.game_id,
          COALESCE(e.release_date, g.initial_release_date::date) AS release_date,
          CASE WHEN e.game_id IS NOT NULL THEN e.date_precision
               WHEN g.initial_release_date IS NOT NULL THEN 'day'
               ELSE 'tba' END AS date_precision
        FROM gamedb_games g
        LEFT JOIN (
          SELECT DISTINCT ON (r.game_id) r.game_id, r.release_date, r.date_precision
          FROM gamedb_releases r
          WHERE r.release_date IS NOT NULL AND r.game_id IN (SELECT game_id FROM links)
          ORDER BY r.game_id, #{PERIOD_ENDS_SQL}, #{PRECISION_RANK_SQL}
        ) e ON e.game_id = g.game_id
        WHERE g.game_id IN (SELECT game_id FROM links)
      SQL
    end

    def dated_sql
      if kind == :company
        return "SELECT l.holder_id, l.game_id, f.release_date, f.date_precision FROM links l " \
               "JOIN first_release f ON f.game_id = l.game_id"
      end

      <<~SQL.squish
        SELECT l.holder_id, l.game_id,
          CASE WHEN h.game_id IS NOT NULL THEN h.release_date ELSE f.release_date END AS release_date,
          CASE WHEN h.game_id IS NOT NULL THEN h.date_precision ELSE f.date_precision END AS date_precision
        FROM links l
        JOIN first_release f ON f.game_id = l.game_id
        LEFT JOIN (
          SELECT DISTINCT ON (r.platform_id, r.game_id) r.platform_id AS holder_id, r.game_id, r.release_date,
            r.date_precision
          FROM gamedb_releases r
          WHERE r.game_id IN (SELECT game_id FROM links)
          ORDER BY r.platform_id, r.game_id, #{PERIOD_ENDS_SQL} ASC NULLS LAST, #{PRECISION_RANK_SQL}
        ) h ON h.holder_id = l.holder_id AND h.game_id = l.game_id
      SQL
    end
  end
end
