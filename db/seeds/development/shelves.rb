# frozen_string_literal: true

# Every seeded member's shelves, all on real games: Collection, Backlog, Now
# Playing (each with an open Playthrough), Completions with Started and
# Finished days, Favorites, and a few Hidden Platforms. dev_admin and
# party_member get deep shelves; the rest vary.
#
# Three members also work through a whole Franchise's Mainline games so
# /franchises has progress to show: dev_admin finishes Final Fantasy (a
# Conquest), lore_reader finishes Dragon Quest, party_member is part-way
# through Ys. Playtime comes from Playtime::CompletionSeed, as at launch.
#
# Each member draws from their own DevSeed.rng, so a re-run picks the same
# games and finds the rows it wrote before.
puts "Seeding shelves..."

# challenges.rb adds Completions of its own (tagged, rebuilt every run). Drop
# them first so this file and reviews.rb see the same Completions on every
# run, not the ones a previous run's challenges.rb left behind.
UserGameCompletion.where(user_id: DevSeed.members.values.map(&:user_id), note: DevSeed::CHALLENGE_COMPLETION_NOTE)
  .delete_all

RICH = %w[dev_admin party_member].freeze
FRANCHISE_RUNS = {
  "dev_admin" => [ "Final Fantasy", nil ],
  "lore_reader" => [ "Dragon Quest", nil ],
  "party_member" => [ "Ys", 3 ] # leaves the last three Mainline games unplayed
}.freeze
NOW_PLAYING_NOTES = [
  "Halfway through chapter four.", "Grinding before the next boss.", "Just started, loving it so far.",
  "Doing every side quest this time.", "Back after a long break.", nil, nil
].freeze
COMPLETION_TYPES = [ "Main Story", "Main Story", "Main Story", "Main Story + Side Content", "Completionist" ].freeze
OWNERSHIP = %w[Digital Digital Digital Physical Physical Subscription].freeze

pool = DevSeed.released
platform_of = ->(game, rng) { game.platforms.to_a.sample(random: rng) }
franchise_ids = []

DevSeed.members.each_value do |user|
  rng = DevSeed.rng("shelves:#{user.username}")
  rich = RICH.include?(user.username)
  shuffled = pool.shuffle(random: rng)

  completions = shuffled.shift(rich ? 25 : rng.rand(4..14))
  if (run = FRANCHISE_RUNS[user.username])
    franchise = GamedbFranchise.find_by!(name: run.first)
    franchise_ids << franchise.franchise_id
    mainline = GamedbGame.where(game_id: Franchises::Progress.mainline_game_ids(franchise.franchise_id))
      .where(initial_release_date: ..Time.current).includes(:platforms).order(:initial_release_date).to_a
    mainline = mainline.first(mainline.size - run.last) if run.last
    shuffled -= mainline
    completions = (mainline + completions).uniq
  end
  now_playing = shuffled.shift(rich ? 3 : rng.rand(1..2))
  backlog = shuffled.shift(rich ? 15 : rng.rand(3..10))
  owned_extra = shuffled.shift(rich ? 12 : rng.rand(2..8))

  # Completions: finished some day in the last three years, started a few
  # days to a few months before.
  completions.each_with_index do |game, index|
    finished = ClubDay.today - rng.rand(3..1_100)
    completion = UserGameCompletion.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id)
    completion.assign_attributes(
      platform: platform_of.call(game, rng),
      completion_type: COMPLETION_TYPES.sample(random: rng),
      completed_at: finished,
      started_at: finished - rng.rand(5..120),
      final_playtime_hrs: rng.rand(8..95),
      note: index.zero? ? "One of my all-time favourites." : nil
    )
    completion.save! if completion.changed?
  end

  # Collection: everything finished, now playing or extra, plus a few backlog
  # games, on one of the game's own platforms.
  (completions + now_playing + owned_extra + backlog.first(backlog.size / 2)).each do |game|
    platform = platform_of.call(game, rng)
    ownership = OWNERSHIP.sample(random: rng)
    UserGameCollection.find_or_create_by!(
      user_id: user.user_id, gamedb_game_id: game.game_id, platform_id: platform&.platform_id, ownership_type: ownership
    )
  end

  backlog.each_with_index do |game, index|
    entry = UserGameBacklog.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id,
      platform_id: platform_of.call(game, rng)&.platform_id)
    entry.update!(sort_order: index + 1, note: index.zero? ? "Next up after the current GOTM." : entry.note)
  end

  now_playing.each_with_index do |game, index|
    started = rng.rand(2..40).days.ago.beginning_of_hour
    entry = UserNowPlaying.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id)
    entry.assign_attributes(platform: platform_of.call(game, rng), note: NOW_PLAYING_NOTES.sample(random: rng),
      sort_order: index + 1, added_at: started)
    entry.save! if entry.changed?

    playthrough = UserGamePlaythrough.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id,
      ended_at: nil)
    playthrough.assign_attributes(started_at: started, baseline_minutes: 0,
      manual_total_minutes: rng.rand(60..2_400))
    playthrough.save! if playthrough.changed?
  end

  completions.first(rich ? 8 : rng.rand(2..5)).each_with_index do |game, index|
    UserGameFavorite.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id)
      .update!(sort_order: index + 1)
  end
end

# Some members hide the platforms they never touch.
{
  "dev_admin" => %w[LEGACYMOBILE55 SATELLAVIEW306 STEAMVR163],
  "speedrunner" => %w[ANDROID34 IOS39],
  "crpg_carl" => %w[NINTENDO3DS37 NINTENDODS20 WIIU41]
}.each do |username, codes|
  GamedbPlatform.where(platform_code: codes).find_each do |platform|
    MemberHiddenPlatform.find_or_create_by!(user_id: DevSeed.member(username).user_id, platform_id: platform.platform_id)
  end
end

# Launch-day playtime from the Completions' hours, then the Conquests those
# Completions earn. Both only ever add what is missing, so a re-run is a no-op.
Playtime::CompletionSeed.call
GamedbFranchise.where(franchise_id: franchise_ids).find_each do |franchise|
  Franchises::ConquestCheck.new(announce: false).for_franchise(franchise)
end

seeded = DevSeed.members.values.map(&:user_id)
puts "  #{UserGameCollection.where(user_id: seeded).count} collection, " \
     "#{UserGameBacklog.where(user_id: seeded).count} backlog, " \
     "#{UserNowPlaying.where(user_id: seeded).count} now playing, " \
     "#{UserGameCompletion.where(user_id: seeded).count} completions, " \
     "#{UserGameFavorite.where(user_id: seeded).count} favorites, " \
     "#{UserGameManualPlaytime.where(user_id: seeded).count} playtimes, " \
     "#{UserFranchiseConquest.where(user_id: seeded).count} conquests"
