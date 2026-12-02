# frozen_string_literal: true

module Franchises
  # Franchise Progress (spec api#457, ticket api#461): how far members have
  # got through a Franchise.
  #
  # Three meters, each `{ done, total, playtime_minutes }`:
  # - `mainline`: the Mainline games;
  # - `spin_offs`: the Spin-offs (Gamedb::FranchiseGames `other`);
  # - `all`: both together.
  # A game is done when the member holds any Game Completion for it, counted
  # once however many they hold; an Alternate Version's Completion doesn't
  # count for it. Add-ons are left out, whatever their Mainline mark. A
  # meter with `total` 0 is empty. Playtime comes from Playtime::Ledger.
  # The counting is Gamedb::ProgressTally's, with no Platform.
  #
  #   progress = Franchises::Progress.new(franchise)
  #   progress.for(user_id)   # one member: meters, conquered_at, games
  #   progress.members        # the members table, ranked
  class Progress
    # Most thorough first: the type a game shows when it has several.
    COMPLETION_TYPES = Gamedb::ProgressTally::COMPLETION_TYPES

    # The Mainline game ids that count towards a Conquest: Mainline links
    # that aren't Add-ons.
    def self.mainline_game_ids(franchise_id)
      GamedbGameFranchise.where(franchise_id: franchise_id, mainline: true)
        .joins(:game).where(gamedb_games: { parent_igdb_id: nil }).pluck(:game_id)
    end

    attr_reader :franchise, :mainline, :spin_offs

    def initialize(franchise)
      @franchise = franchise
      games = Gamedb::FranchiseGames.of(franchise)
      @mainline = games.fetch(:mainline)
      @spin_offs = games.fetch(:other)
    end

    def mainline_ids = @mainline_ids ||= mainline.map { |game| game[:game_id] }

    def spin_off_ids = @spin_off_ids ||= spin_offs.map { |game| game[:game_id] }

    def game_ids = mainline_ids + spin_off_ids

    # One member's progress: `{ user_id, franchise_id, conquered_at, meters,
    # games: { mainline, spin_offs } }`, each game as Gamedb::FranchiseGames
    # gives it plus `done`, `completion_type` and `playtime_minutes`.
    def for(user_id)
      user_id = user_id.to_s
      tally = tally(user_ids: [ user_id ])
      conquered_at = conquests(user_ids: [ user_id ])[user_id]
      { user_id: user_id, franchise_id: franchise.franchise_id,
        conquered_at: conquered_at, meters: meters(tally, user_id),
        games: { mainline: game_rows(tally, user_id, mainline), spin_offs: game_rows(tally, user_id, spin_offs) } }
    end

    # The members table: every current member with Playtime or a Game
    # Completion here, or a Conquest. Each row `{ user (RpgClubUser),
    # meters, conquered_at }`. Conquered first, earliest first; then by
    # Mainline done (the whole Franchise when it has no Mainline games),
    # then by Playtime.
    def members
      tally = tally(user_ids: nil)
      conquered = conquests(user_ids: nil)
      rows = tally.members(also: conquered.keys).map do |user|
        { user: user, meters: meters(tally, user.user_id), conquered_at: conquered[user.user_id] }
      end
      rows.sort_by { |row| rank(row) }
    end

    # The meters for one member, from a Gamedb::ProgressTally of the
    # Franchise's games.
    def meters(tally, user_id)
      { mainline: tally.meter(user_id, among: mainline_ids),
        all: tally.meter(user_id),
        spin_offs: tally.meter(user_id, among: spin_off_ids) }
    end

    private

    # Any Game Completion and all Playtime count (no Platform).
    def tally(user_ids:) = Gamedb::ProgressTally.new(game_ids, user_ids: user_ids)

    # { user_id => conquered_at } for some members (all when nil).
    def conquests(user_ids:)
      scope = UserFranchiseConquest.where(franchise_id: franchise.franchise_id)
      scope = scope.where(user_id: user_ids) if user_ids
      scope.pluck(:user_id, :conquered_at).to_h
    end

    def game_rows(tally, user_id, games)
      games.map do |game|
        id = game[:game_id]
        game.slice(:game_id, :title, :cover_url, :release_year)
          .merge(done: tally.done?(user_id, id), completion_type: tally.completion_type(user_id, id),
            playtime_minutes: tally.minutes(user_id, id))
      end
    end

    def rank(row)
      ranked = mainline_ids.empty? ? row[:meters][:all] : row[:meters][:mainline]
      conquered = row[:conquered_at]
      [ conquered ? 0 : 1, conquered.to_f,
        *Gamedb::ProgressTally.rank_key(ranked[:done], row[:meters][:all][:playtime_minutes], row[:user].user_id) ]
    end
  end
end
