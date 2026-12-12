# frozen_string_literal: true

module Achievements
  # Relinks wild (unlinked) Achievement Sets when a new GameDB game appears,
  # so a game created after its sets were synced still gets linked. Enqueued
  # by GamedbGame's after_create_commit. Title matching only: the linker runs
  # with `auto_create_igdb: false`, so this job can never create games.
  class RelinkUnlinkedSetsJob < ApplicationJob
    queue_as :default

    discard_on ActiveJob::DeserializationError

    def perform(game)
      AchievementSet.where(game_id: nil)
        .select { |set| title_matches?(set, game) }
        .each { |set| LinkSetToGame.new(set, auto_create_igdb: false).call }
    end

    private

    def title_matches?(set, game)
      Imports::TitleNormalizer.exact_match?(set.title, game.title) ||
        Imports::TitleNormalizer.exact_match?(Imports::TitleNormalizer.without_edition(set.title), game.title)
    end
  end
end
