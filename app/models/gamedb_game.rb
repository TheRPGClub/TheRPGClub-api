# frozen_string_literal: true

class GamedbGame < ApplicationRecord
  self.table_name = "gamedb_games"
  self.primary_key = "game_id"

  belongs_to :collection,
    class_name: "GamedbCollection",
    foreign_key: :collection_id,
    optional: true,
    inverse_of: :games

  has_many :releases,
    class_name: "GamedbRelease",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :images,
    class_name: "GamedbGameImage",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :achievement_sets,
    class_name: "AchievementSet",
    foreign_key: :game_id,
    dependent: nil, # on delete nullify
    inverse_of: :game
  has_many :game_platforms,
    class_name: "GamedbGamePlatform",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  # Ordered by name so the set is stable between renders. Unlike the sibling
  # taxonomy associations below — which GamesController#relations_data orders at
  # the call site — this one is preloaded, for the game shape embedded in the
  # nomination board and the dashboard cards (GameWithPlatformsResource), and a
  # preload takes no call-site order.
  has_many :platforms,
    -> { order(:platform_name) },
    through: :game_platforms,
    source: :platform

  has_many :game_companies,
    class_name: "GamedbGameCompany",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :companies,
    through: :game_companies,
    source: :company

  has_many :game_franchises,
    class_name: "GamedbGameFranchise",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :franchises,
    through: :game_franchises,
    source: :franchise

  has_many :game_genres,
    class_name: "GamedbGameGenre",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :genres,
    through: :game_genres,
    source: :genre

  has_many :game_engines,
    class_name: "GamedbGameEngine",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :engines,
    through: :game_engines,
    source: :engine

  has_many :game_modes,
    class_name: "GamedbGameMode",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :modes,
    through: :game_modes,
    source: :mode

  has_many :game_perspectives,
    class_name: "GamedbGamePerspective",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :perspectives,
    through: :game_perspectives,
    source: :perspective

  has_many :game_themes,
    class_name: "GamedbGameTheme",
    foreign_key: :game_id,
    dependent: nil,
    inverse_of: :game
  has_many :themes,
    through: :game_themes,
    source: :theme

  has_many :user_game_collections,
    class_name: "UserGameCollection",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :user_game_completions,
    class_name: "UserGameCompletion",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :user_favorites,
    class_name: "UserGameFavorite",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :reviews,
    class_name: "UserGameReview",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :user_now_playing_entries,
    class_name: "UserNowPlaying",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :journal_entries,
    class_name: "UserGameJournalEntry",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :user_backlog_entries,
    class_name: "UserGameBacklog",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :gotm_entries,
    class_name: "GotmEntry",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :nr_gotm_entries,
    class_name: "NrGotmEntry",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :goty_nominations,
    class_name: "GotyNomination",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :goty_candidates,
    class_name: "GotyCandidate",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :goty_ballot_votes,
    class_name: "GotyBallotVote",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :goty_winners,
    class_name: "GotyWinner",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :gotm_nominations,
    class_name: "GotmNomination",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :nr_gotm_nominations,
    class_name: "NrGotmNomination",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :gotm_votes,
    class_name: "GotmVote",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :nr_gotm_votes,
    class_name: "NrGotmVote",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_many :game_keys,
    class_name: "RpgClubGameKey",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game
  has_one :hltb_cache,
    class_name: "RpgClubHltbCache",
    foreign_key: :gamedb_game_id,
    dependent: nil,
    inverse_of: :game

  SUMMARY_COLUMNS = %i[
    game_id title description igdb_id slug total_rating igdb_url created_at updated_at
    featured_video_url initial_release_date collection_id parent_igdb_id parent_game_name
    thumbnail_bad thumbnail_approved
  ].freeze

  GOTM_WON_SQL = <<~SQL.squish.freeze
    EXISTS (SELECT 1 FROM gotm_entries WHERE gotm_entries.gamedb_game_id = gamedb_games.game_id)
  SQL
  NR_GOTM_WON_SQL = <<~SQL.squish.freeze
    EXISTS (SELECT 1 FROM nr_gotm_entries WHERE nr_gotm_entries.gamedb_game_id = gamedb_games.game_id)
  SQL

  scope :without_images, lambda {
    select(*SUMMARY_COLUMNS,
      "(#{GOTM_WON_SQL}) AS gotm_won",
      "(#{NR_GOTM_WON_SQL}) AS nr_gotm_won")
  }

  # The month each track last won (the highest round's `month_year`), null
  # when it never did, as games#show serves them. Chained after
  # `without_images` for the review lists' track pills.
  GOTM_MONTH_YEAR_SQL = <<~SQL.squish.freeze
    (SELECT gotm_entries.month_year FROM gotm_entries WHERE gotm_entries.gamedb_game_id = gamedb_games.game_id
      ORDER BY gotm_entries.round_number DESC LIMIT 1)
  SQL
  NR_GOTM_MONTH_YEAR_SQL = <<~SQL.squish.freeze
    (SELECT nr_gotm_entries.month_year FROM nr_gotm_entries WHERE nr_gotm_entries.gamedb_game_id = gamedb_games.game_id
      ORDER BY nr_gotm_entries.round_number DESC LIMIT 1)
  SQL

  scope :with_track_months, lambda {
    select("#{GOTM_MONTH_YEAR_SQL} AS gotm_month_year", "#{NR_GOTM_MONTH_YEAR_SQL} AS nr_gotm_month_year")
  }

  scope :gotm_winners, -> { where(GOTM_WON_SQL) }
  scope :nr_gotm_winners, -> { where(NR_GOTM_WON_SQL) }
  scope :any_winners, -> { where("#{GOTM_WON_SQL} OR #{NR_GOTM_WON_SQL}") }

  # The title with a trailing ", The/A/An" dropped (Gamedb::TitleArticle.strip
  # for stored titles), so searches compare against the significant words.
  BARE_TITLE_SQL = <<~'SQL'.squish.freeze
    regexp_replace(gamedb_games.title, ',\s*(the|a|an)$', '', 'i')
  SQL

  before_validation { self.title = Gamedb::TitleArticle.to_end(title) if title_changed? && title }

  # A newly created game may be the match wild Achievement Sets were waiting
  # for; see Achievements::RelinkUnlinkedSetsJob.
  after_create_commit { Achievements::RelinkUnlinkedSetsJob.perform_later(self) }

  validates :title, presence: true

  def cover_url
    primary_image_url("cover")
  end

  def art_url
    primary_image_url("artwork")
  end

  def logo_url
    primary_image_url("logo")
  end

  # Always reads the loaded `images` association (loading it if needed, one
  # query for every kind) rather than a per-kind `images.where(...)`: a list
  # that forgets to preload `game: :images` then costs 1 query per game, not
  # 3, and is an association load Bullet sees and raises on in specs.
  def primary_image_url(kind)
    images
      .select { |image| image.kind == kind }
      .min_by { |image| [ image.is_primary ? 0 : 1, image.position.to_i, image.image_id.to_i ] }
      &.url
  end

  # A leading or trailing article in the query is ignored, so "The Last of
  # Us", "Last of Us" and "Last of Us, The" all rank "Last of Us, The" as an
  # exact match.
  def self.search(query)
    bare = Gamedb::TitleArticle.strip(query)
    escaped = sanitize_sql_like(bare)

    without_images
      .where(
        <<~SQL.squish,
          title ILIKE :term
          OR slug ILIKE :term
          OR EXISTS (
            SELECT 1
            FROM gamedb_search_synonyms s
            WHERE s.term_text ILIKE :term
              AND #{BARE_TITLE_SQL} ILIKE '%' || regexp_replace(s.term_text, '^(the|a|an)\\s+', '', 'i') || '%'
          )
        SQL
        term: "%#{escaped}%"
      )
      .order(
        Arel.sql(
          sanitize_sql_array(
            [
              <<~SQL.squish,
                CASE
                  WHEN lower(#{BARE_TITLE_SQL}) = lower(:exact) THEN 0
                  WHEN title ILIKE :prefix THEN 1
                  ELSE 2
                END,
                total_rating DESC NULLS LAST,
                title ASC
              SQL
              { exact: bare, prefix: "#{escaped}%" }
            ]
          )
        )
      )
  end

  def alternate_games
    alternate_ids = GamedbGameAlternate
      .where("game_id = :id OR alt_game_id = :id", id: game_id)
      .pluck(:game_id, :alt_game_id)
      .flatten
      .uniq
      .excluding(game_id)

    GamedbGame.without_images.where(game_id: alternate_ids).preload(:images).order(:title)
  end
end
