# frozen_string_literal: true

module Achievements
  # Best-effort link of an Achievement Set to a GameDB game (research §6).
  #
  # - Steam: the global `rpg_club_steam_app_gamedb_map` decides when it has a
  #   row (mapped links, skipped stays unlinked); without a row the set falls
  #   back to title matching, then to IGDB auto-create (Imports::IgdbCandidateSearch
  #   + Imports::IgdbGameResolver) when exactly one IGDB hit exactly matches
  #   the title. The IGDB step is skipped when `auto_create_igdb: false`.
  # - RetroAchievements and PSN: title matching through the import matcher
  #   (Imports::CandidateFinder + TitleNormalizer.exact_match?).
  #
  # Title matching (Imports::UniqueTitleMatch) links only when exactly one
  # GameDB candidate is an exact match, trying the Provider title first, then
  # the title without edition noise. Ambiguous or missing matches leave
  # `game_id` nil. A set that is already linked is never relinked here; manual
  # fixes go through the admin PATCH endpoint.
  class LinkSetToGame
    def self.call(set, **)
      new(set, **).call
    end

    # Retries every unlinked set (the `achievements:link_sets` rake task).
    # Returns how many sets it linked.
    def self.link_unlinked
      AchievementSet.where(game_id: nil).find_each.count { |set| call(set).game_id.present? }
    end

    def initialize(set, candidate_search: nil, game_resolver: nil, auto_create_igdb: true)
      @set = set
      @candidate_search = candidate_search
      @game_resolver = game_resolver
      @auto_create_igdb = auto_create_igdb
    end

    def call
      return @set if @set.game_id.present?

      game_id = @set.steam? ? steam_game_id : title_game_id
      @set.update!(game_id:) if game_id
      @set
    end

    private

    def steam_game_id
      map = RpgClubSteamAppGamedbMap.find_by(steam_app_id: @set.external_id.to_i)
      if map.nil?
        title_game_id || (@auto_create_igdb ? igdb_game_id : nil)
      else
        map.gamedb_game_id if map.status == "mapped" && GamedbGame.exists?(game_id: map.gamedb_game_id)
      end
    end

    # Steam sets only, reached only with no map row and no title match:
    # search IGDB for the title and proceed only when exactly one distinct
    # igdb_id exactly matches it. An already-imported hit links straight to
    # its GameDB game; otherwise the resolver imports it from IGDB and a
    # mapped steam map row is written for the appid. Failures leave the set
    # unlinked; linking must never break or block a sync.
    def igdb_game_id
      hits = candidate_search.search(@set.title)
      exact_hits = hits.select { |hit| Imports::TitleNormalizer.exact_match?(@set.title, hit[:name]) }
      unique_hits = exact_hits.uniq { |hit| hit[:igdb_id] }
      return nil unless unique_hits.size == 1

      hit = unique_hits.first
      return GamedbGame.find_by(igdb_id: hit[:igdb_id])&.game_id if hit[:already_imported]

      resolve_igdb_hit(hit)
    rescue Igdb::Client::ConfigurationError, Igdb::Client::RequestError, *Imports::IgdbGameResolver::IMAGE_ERRORS => error
      Rails.logger.warn("[Achievements::LinkSetToGame] IGDB auto-create failed for set #{@set.id} " \
        "(#{@set.provider} #{@set.external_id}): #{error.class}: #{error.message}")
      nil
    end

    def resolve_igdb_hit(hit)
      result = game_resolver.resolve(hit[:igdb_id])
      return nil unless result.ok? && result.game

      map = RpgClubSteamAppGamedbMap.find_or_initialize_by(steam_app_id: @set.external_id.to_i)
      map.update!(gamedb_game_id: result.game.game_id, status: "mapped")
      result.game.game_id
    end

    def title_game_id
      Imports::UniqueTitleMatch.call(@set.title).game_id
    end

    # Built lazily, so sets that link by map row or title never build them.
    def candidate_search
      @candidate_search ||= Imports::IgdbCandidateSearch.new
    end

    def game_resolver
      @game_resolver ||= Imports::IgdbGameResolver.new
    end
  end
end
