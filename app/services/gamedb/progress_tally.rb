# frozen_string_literal: true

module Gamedb
  # The progress engine (ticket api#540, spec api#539): how far members have
  # got through any set of GameDB games. Franchise Progress (Franchises::
  # Progress) and Library Progress (Platform and Company pages) are callers.
  #
  # Add-ons are left out of `game_ids` whatever is passed in. A game is
  # completed when the member holds a Game Completion of that very game,
  # counted once however many they hold; an Alternate Version's Completion
  # doesn't count for it.
  #
  # Two counting rules:
  # - `platform_id: nil` (Franchises, Companies): any Game Completion of the
  #   game, and all its Playtime (Playtime::Ledger's total).
  # - `platform_id: id` (a Platform's Library, strict): only Game Completions
  #   recorded on that Platform, and only Playtime attributable to it: Manual
  #   Playtime entries on it, plus counted Provider figures whose platform
  #   label resolves to it. An unresolved label counts for nothing.
  #
  # One tally reads everything for its members (`user_ids`, every member when
  # nil) in a bounded number of queries, however many games and members:
  # the Completions, the Ledger's batch, and the current members when asked.
  #
  #   tally = Gamedb::ProgressTally.new(ids, platform_id: ps2.platform_id)
  #   tally.meter(user_id)                # { done, total, playtime_minutes }
  #   tally.meter(user_id, among: rpgs)   # the same over some of the games
  #   tally.played(user_id)               # played, not completed, here
  #   tally.leaderboard                   # [{ user, meter }], ranked
  #   tally.leaderboard(among: rpgs)      # the same over some of the games
  #   tally.completers(game_id)           # who completed it
  #   tally.club_meter                    # { done, total }
  class ProgressTally
    # Most thorough first: the type a game shows when it has several.
    COMPLETION_TYPES = [ "Completionist", "Main Story + Side Content", "Main Story" ].freeze

    Completion = Struct.new(:user_id, :game_id, :platform_id, :completion_type)

    # The leaderboard order: completed count first, then Playtime, then
    # member id for a stable tie. Callers with their own order (Franchise
    # Progress puts Conquerors first) build on it.
    def self.rank_key(done, minutes, user_id) = [ -done, -minutes, user_id.to_s ]

    attr_reader :game_ids, :platform_id

    def initialize(game_ids, platform_id: nil, user_ids: nil)
      @game_ids = without_add_ons(game_ids.map(&:to_i).uniq)
      @game_set = @game_ids.to_set
      @platform_id = platform_id&.to_i
      @user_ids = user_ids&.map(&:to_s)
    end

    def done?(user_id, game_id) = counted.key?([ user_id.to_s, game_id.to_i ])

    # Whether the member's Game Completion of the game counts on another
    # Platform, strictly, whatever this tally's own rule: for a reader of
    # many Platforms at once (the /platforms index) that would otherwise need
    # a tally per Platform.
    def done_on?(user_id, game_id, platform_id)
      by_pair.fetch([ user_id.to_s, game_id.to_i ], []).any? { |completion| completion.platform_id == platform_id.to_i }
    end

    # The most thorough type among the member's counted Completions of the
    # game; nil when it isn't completed.
    def completion_type(user_id, game_id)
      counted[[ user_id.to_s, game_id.to_i ]]&.map(&:completion_type)
        &.min_by { |type| COMPLETION_TYPES.index(type) || COMPLETION_TYPES.size }
    end

    # The member's counted Playtime on the game, in minutes.
    def minutes(user_id, game_id) = playtime.fetch([ user_id.to_s, game_id.to_i ], 0)

    # The member's Playtime on the game attributable to one Platform,
    # strictly, whatever this tally's own rule (the /platforms index, as
    # `done_on?`).
    def minutes_on(user_id, game_id, platform_id)
      entry = ledger[[ user_id.to_s, game_id.to_i ]]
      entry ? minutes_for(entry, platform_id.to_i) : 0
    end

    # How many of the games (or of `among`) the member has played but not
    # completed under the rule: counted Playtime, no counted Game
    # Completion ("played, not finished").
    def played(user_id, among: nil)
      among_ids(among).count { |id| !done?(user_id, id) && minutes(user_id, id).positive? }
    end

    # `{ done, total, playtime_minutes }` over the games, or over those of
    # `among` that are in the tally (so Add-ons stay out of any subset).
    def meter(user_id, among: nil)
      ids = among_ids(among)
      { done: ids.count { |id| done?(user_id, id) }, total: ids.size,
        playtime_minutes: ids.sum { |id| minutes(user_id, id) } }
    end

    # The other Platforms (ids, ascending) the member completed the game on
    # when the rule doesn't count it as completed here ("beaten on PS5").
    # Always empty when counting any Game Completion.
    def completed_elsewhere(user_id, game_id)
      return [] if platform_id.nil? || done?(user_id, game_id)

      by_pair.fetch([ user_id.to_s, game_id.to_i ], []).filter_map(&:platform_id).uniq.sort
    end

    # How many of the member's Game Completions of these games have no
    # platform recorded (each counts on no Platform's Library).
    def without_platform(user_id)
      user_id = user_id.to_s
      completions.count { |completion| completion.user_id == user_id && completion.platform_id.nil? }
    end

    # Members with progress counted here: a counted Game Completion, or
    # counted Playtime above 0. Current or not.
    def user_ids = (counted.keys.map(&:first) + playtime.keys.map(&:first)).uniq

    # The current members (RpgClubUser, image columns left out) with
    # progress counted here, plus any of `also` (e.g. Franchise Conquerors).
    def members(also: [])
      return current_members if also.empty?

      RpgClubUser.without_images.where(user_id: (user_ids + also.map(&:to_s)).uniq, server_left_at: nil).to_a
    end

    # The leaderboard: `[{ user, meter }]` for the current members with
    # progress here, ranked by ProgressTally.rank_key. With `among` (a Library
    # filtered to a genre or theme, spec api#539), each meter is over those of
    # `among` in the tally, and only the members with a counted completion or
    # Playtime among them are on it.
    def leaderboard(among: nil)
      rows = members.map { |user| { user: user, meter: meter(user.user_id, among: among) } }
      rows = rows.select { |row| row[:meter][:done].positive? || row[:meter][:playtime_minutes].positive? } if among
      rows.sort_by { |row| self.class.rank_key(row[:meter][:done], row[:meter][:playtime_minutes], row[:user].user_id) }
    end

    # The current members whose Game Completion of the game counts here.
    def completers(game_id) = completers_by_game.fetch(game_id.to_i, [])

    # `{ done, total }`: how many of the games (or of `among`) at least one
    # current member has completed under the rule.
    def club_meter(among: nil)
      ids = among_ids(among)
      { done: ids.count { |id| completers_by_game.key?(id) }, total: ids.size }
    end

    private

    def current_members
      @current_members ||= RpgClubUser.without_images.where(user_id: user_ids, server_left_at: nil).to_a
    end

    def completers_by_game
      @completers_by_game ||= begin
        current = current_members.to_set(&:user_id)
        counted.keys.select { |user_id, _game_id| current.include?(user_id) }
          .group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
      end
    end

    # { [user_id, game_id] => [Completion] }, on any platform.
    def by_pair = @by_pair ||= completions.group_by { |completion| [ completion.user_id, completion.game_id ] }

    def among_ids(among) = among ? among.map(&:to_i).uniq.select { |id| @game_set.include?(id) } : game_ids

    def without_add_ons(ids)
      return ids if ids.empty?

      full = GamedbGame.where(game_id: ids, parent_igdb_id: nil).pluck(:game_id).to_set
      ids.select { |id| full.include?(id) }
    end

    # Every Completion of the games by the tally's members, on any platform.
    def completions
      @completions ||= if game_ids.empty? || @user_ids&.empty?
        []
      else
        scope = UserGameCompletion.where(gamedb_game_id: game_ids)
        scope = scope.where(user_id: @user_ids) if @user_ids
        scope.pluck(:user_id, :gamedb_game_id, :platform_id, :completion_type).map { |row| Completion.new(*row) }
      end
    end

    # { [user_id, game_id] => [Completion] } for the Completions the rule counts.
    def counted
      @counted ||= by_pair.transform_values { |list| list.select { |completion| counts?(completion) } }
        .reject { |_pair, list| list.empty? }
    end

    def counts?(completion) = platform_id.nil? || completion.platform_id == platform_id

    # { [user_id, game_id] => minutes } the rule counts, pairs above 0 only.
    def playtime
      @playtime ||= ledger.transform_values { |entry| platform_id ? minutes_for(entry, platform_id) : entry.total_minutes }
        .select { |_pair, minutes| minutes.positive? }
    end

    # { [user_id, game_id] => Playtime::Ledger entry } for the games.
    def ledger
      @ledger ||= if game_ids.empty? || @user_ids&.empty?
        {}
      else
        Playtime::Ledger.new(user_ids: @user_ids, game_ids: game_ids).index_by { |entry| [ entry.user_id, entry.game_id ] }
      end
    end

    # An entry's Playtime attributable to one Platform: Manual entries on it
    # and counted Provider figures that resolve to it.
    def minutes_for(entry, on)
      entry.manual_entries.select { |manual| manual.platform_id == on }.sum(&:minutes) +
        entry.provider_sets.select { |set| set.counted && set.platform_id == on }.sum(&:minutes)
    end
  end
end
