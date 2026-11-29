# frozen_string_literal: true

# Challenges in every Format and state, built on the real seeded games:
#
#   Years Alive             Slots, Always Open, birth year -> this year; Active
#                           Runs for every member who gave a birth year.
#   Final Fantasy Winter    Pool, Seasonal (1 Nov - 28 Feb) from the Final
#                           Fantasy franchise plus two Core Games; this season
#                           is open, last season's Runs are Finished/Expired.
#                           Carries pending and decided Pool Proposals.
#   Short RPG Summer        Pool, Seasonal (1 Jun - 31 Aug) fed by a Game List
#                           (a list feeds one Challenge at most); Closed now.
#   Hidden Gems             Pool, Always Open, member-hosted, hand-picked
#                           Core/Optional/excluded games.
#   Ys Marathon 2026        Pool, Always Open with an end date that has passed.
#   Secret Santa            Assignment: 2024 Edition ended, 2025 revealed and
#                           being played, 2026 in sign-up.
#   Dragon Quest Spring     Pool, Seasonal, opens in March (upcoming).
#   Staff draft             Hidden.
#
# Rows are written directly, not through Challenges::Runs/Editions, because
# those refuse anything outside today's window and queue Discord
# announcements. Run entries still come from the real rule: each member gets
# Completions (note seeded_note) and Challenges::Progress.refresh counts them,
# with `now:` set in the past for past seasons (so current Runs are
# created only after those, in `later`). Re-running deletes and
# rebuilds everything this file owns, drawing from DevSeed.rng("challenges").
puts "Seeding challenges..."

rng = DevSeed.rng("challenges")
today = Challenges.today
members = DevSeed.members
admin = DevSeed.admin
seeded_note = DevSeed::CHALLENGE_COMPLETION_NOTE
list_name = "Challenge list: Short RPGs for summer"

noon = ->(date) { ClubDay.noon(date) }
ago = ->(days) { today - days }

# --- reset what this file owns -------------------------------------------
names = [ "Years Alive", "Final Fantasy Winter", "Short RPG Summer", "Hidden Gems", "Ys Marathon 2026",
          "Secret Santa", "Dragon Quest Spring", "Staff draft: Soulslike Gauntlet" ]
owned = Challenge.where(name: names)
run_ids = ChallengeRun.where(challenge_id: owned.select(:id)).select(:id)
ChallengeRunEntry.where(run_id: run_ids).delete_all
ChallengeRun.where(challenge_id: owned.select(:id)).delete_all
edition_ids = ChallengeEdition.where(challenge_id: owned.select(:id)).select(:id)
ChallengeEditionSignup.where(edition_id: edition_ids).delete_all
ChallengeEdition.where(challenge_id: owned.select(:id)).delete_all
[ ChallengePoolGame, ChallengePoolFranchise, ChallengePoolCollection, ChallengePoolProposal,
  ChallengePoolListNotice, ChallengeFinishAnnouncement, ChallengeLifecycleStep ].each do |model|
  model.where(challenge_id: owned.select(:id)).delete_all
end
UserGameCompletion.where(user_id: members.values.map(&:user_id), note: seeded_note).delete_all

# --- helpers ----------------------------------------------------------------
challenge = lambda do |name, **attributes|
  record = Challenge.find_or_initialize_by(name: name)
  record.assign_attributes({ description: "", host_user_id: nil, hidden: false, ends_on: nil, ended_at: nil,
                             season_start_month: nil, season_start_day: nil, season_end_month: nil,
                             season_end_day: nil, pool_optional_target: 0, pool_game_list_id: nil,
                             counts_past_play: false, created_by: admin.user_id, updated_by: admin.user_id }
                             .merge(attributes))
  record.save!
  record
end

pool_games = lambda do |record, core: [], optional: [], exclude: []|
  { "core" => core, "optional" => optional, "exclude" => exclude }.each do |inclusion, games|
    games.each do |game|
      ChallengePoolGame.create!(challenge_id: record.id, game_id: game.game_id, inclusion: inclusion,
        added_at: record.created_at)
    end
  end
end

complete = lambda do |user, game, date|
  return if date > today

  # insert! skips Challenges::CountsTowardRuns, which would refresh at the real
  # now and queue Discord announcements; this file refreshes Runs itself.
  UserGameCompletion.insert!({ user_id: user.user_id, gamedb_game_id: game.game_id,
    platform_id: game.platforms.first&.platform_id, completion_type: "Main Story", note: seeded_note,
    started_at: date - rng.rand(5..30), completed_at: noon.call(date),
    final_playtime_hrs: rng.rand(8..70) })
end

run = lambda do |record, user, started_on, **attributes|
  ChallengeRun.create!(challenge: record, user_id: user.user_id, started_at: noon.call(started_on), **attributes)
end

refresh = lambda do |user, on: today|
  Challenges::Progress.refresh(user.user_id, now: noon.call(on) + 11.hours)
end

# Expire whatever a past season or window left Active, as the sweep would.
expire = lambda do |runs, on|
  runs.each { |past| past.reload.active? && past.update!(status: "expired", ended_at: noon.call(on)) }
end

roster = members.values
rpgs = DevSeed.rpgs
non_rpgs = DevSeed.non_rpgs

# --- Years Alive (Slots) ---------------------------------------------------
years_alive = challenge.call("Years Alive",
  description: "Clear one game released in every year you have been alive, from your birth year to this one. " \
               "Past play counts.",
  challenge_format: "slots", schedule: "always_open", slots_first_year: nil, slots_last_year: nil,
  counts_past_play: true, created_at: noon.call(ago.call(400)))

later = []
by_year = DevSeed.released.group_by { |game| game.initial_release_date.year }
later << -> { roster.select(&:birth_year).each_with_index do |user, index|
  started = ago.call(300 - (index * 20))
  run.call(years_alive, user, started, first_year: user.birth_year)
  years = (user.birth_year..today.year).to_a.select { |year| by_year.key?(year) }
  years.sample([ years.size, 3 + rng.rand(10) ].min, random: rng).each do |year|
    complete.call(user, by_year.fetch(year).sample(random: rng), started + rng.rand(1..(today - started).to_i))
  end
end }
# One member gave up on it.
quitter = roster.reject(&:birth_year).first
if quitter && quitter.birth_year.nil?
  run.call(years_alive, quitter, ago.call(200), first_year: 1995, status: "abandoned",
    ended_at: noon.call(ago.call(150)))
end

# --- Final Fantasy Winter (Seasonal Pool, franchise) --------------------------
ff = DevSeed.franchise_games("Final Fantasy")
ff_winter = challenge.call("Final Fantasy Winter",
  description: "Every winter: clear the two Core picks and any three more Final Fantasy games before spring.",
  challenge_format: "pool", schedule: "seasonal", season_start_month: 11, season_start_day: 1,
  season_end_month: 2, season_end_day: 28, pool_optional_target: 3, host_user_id: members.fetch("chocobo_rider").user_id,
  created_at: noon.call(Date.new(today.year - 1, 10, 1)))
ChallengePoolFranchise.create!(challenge_id: ff_winter.id, franchise_id: GamedbFranchise.find_by!(name: "Final Fantasy").franchise_id)
ff_core = ff.select { |game| game.parent_igdb_id.nil? }.first(2)
pool_games.call(ff_winter, core: ff_core)
ff_optional = ff.select { |game| game.parent_igdb_id.nil? } - ff_core

# Last season (1 Nov last year - 28 Feb): Finished and Expired Runs.
last_start = Date.new(today.month >= 11 ? today.year - 1 : today.year - 2, 11, 1)
last_end = Date.new(last_start.year + 1, 2, 28)
past_runs = roster.first(8).each_with_index.map do |user, index|
  past = run.call(ff_winter, user, last_start + index, season_starts_on: last_start, season_ends_on: last_end)
  clears = index.even? ? ff_core + ff_optional.sample(3, random: rng) : ff_optional.sample(rng.rand(1..3), random: rng)
  clears.each_with_index { |game, offset| complete.call(user, game, last_start + 10 + (offset * 20)) }
  refresh.call(user, on: last_end)
  past
end
expire.call(past_runs, last_end + 1)

# This season.
season_start = Date.new(today.month >= 11 ? today.year : today.year - 1, 11, 1)
season_end = Date.new(season_start.year + 1, 2, 28)
later << lambda do
  next unless ff_winter.open?(today)

  roster.drop(4).first(10).each_with_index do |user, index|
    run.call(ff_winter, user, season_start + (index % 5), season_starts_on: season_start, season_ends_on: season_end)
    ff_optional.sample(index % 3, random: rng).each { |game| complete.call(user, game, today - rng.rand(0..(today - season_start).to_i)) }
  end
end
proposed = rpgs.reject { |game| ff.include?(game) }.sample(4, random: rng)
[ [ "side_quester", proposed[0], "pending", nil, "Final Fantasy in spirit, surely?" ],
  [ "jrpg_janet", proposed[1], "pending", nil, nil ],
  [ "grind_enjoyer", proposed[2], "accepted", "optional", "Same team, same vibe." ],
  [ "boss_rusher", proposed[3], "declined", nil, "Not Final Fantasy, but close." ] ]
  .each_with_index do |(username, game, status, accepted_as, note), index|
    decided = status == "pending" ? {} : { decided_by: members.fetch("chocobo_rider").user_id, decided_at: noon.call(ago.call(3)) }
    ChallengePoolProposal.create!(challenge_id: ff_winter.id, game_id: game.game_id, user_id: members.fetch(username).user_id,
      note: note, status: status, accepted_as: accepted_as, created_at: noon.call(ago.call(10 - index)), **decided)
    pool_games.call(ff_winter, optional: [ game ]) if status == "accepted"
  end

# --- Short RPG Summer (Seasonal Pool fed by a Game List) ----------------------
list = GameList.find_or_initialize_by(name: list_name, owner_user_id: members.fetch("tavern_keeper").user_id)
list.update!(description: "Twenty-hour RPGs for the summer Challenge.", visibility: "members", sort: "ranked")
GameListEntry.where(game_list_id: list.id).delete_all
short = rpgs.reject { |game| ff.include?(game) }.sample(14, random: rng)
short.each_with_index do |game, index|
  GameListEntry.create!(game_list_id: list.id, game_id: game.game_id, position: index + 1,
    note: index.zero? ? "Start here." : nil)
end
# A list feeds one Challenge at most: unlink it from anything else first.
Challenge.where(pool_game_list_id: list.id).where.not(name: "Short RPG Summer").update_all(pool_game_list_id: nil)
summer = challenge.call("Short RPG Summer",
  description: "Clear four games from the club's short-RPG list between June and August.",
  challenge_format: "pool", schedule: "seasonal", season_start_month: 6, season_start_day: 1,
  season_end_month: 8, season_end_day: 31, pool_optional_target: 4, pool_game_list_id: list.id,
  host_user_id: members.fetch("tavern_keeper").user_id, created_at: noon.call(ago.call(220)))
summer_start = Date.new(today.month >= 6 ? today.year : today.year - 1, 6, 1)
summer_end = Date.new(summer_start.year, 8, 31)
summer_runs = roster.values_at(1, 3, 5, 7, 9, 11, 13, 15).each_with_index.map do |user, index|
  past = run.call(summer, user, summer_start + index, season_starts_on: summer_start, season_ends_on: summer_end)
  short.sample(index.even? ? 4 : 2, random: rng).each_with_index do |game, offset|
    complete.call(user, game, summer_start + 7 + (offset * 18))
  end
  refresh.call(user, on: summer_end)
  past
end
expire.call(summer_runs, summer_end + 1)

# --- Hidden Gems (Always Open Pool, member-hosted, hand-picked) ---------------
gems_games = (rpgs + non_rpgs).reject { |game| ff.include?(game) || short.include?(game) }
  .select { |game| game.total_rating.to_f.between?(70, 85) }.sample(9, random: rng)
gems = challenge.call("Hidden Gems",
  description: "Three must-plays and five more from Carl's list of underrated games. No deadline.",
  challenge_format: "pool", schedule: "always_open", pool_optional_target: 3,
  host_user_id: members.fetch("crpg_carl").user_id, created_at: noon.call(ago.call(150)))
pool_games.call(gems, core: gems_games.first(3), optional: gems_games[3, 5], exclude: gems_games.last(1))
later << -> { roster.values_at(0, 2, 6, 10, 14, 18, 20).each_with_index do |user, index|
  started = ago.call(140 - (index * 15))
  run.call(gems, user, started)
  gems_games.first(8).sample(index + 1, random: rng).each { |game| complete.call(user, game, started + rng.rand(1..(today - started).to_i)) }
end }

# --- Ys Marathon 2026 (Always Open, ended) -----------------------------------
ys = DevSeed.franchise_games("Ys").select { |game| game.parent_igdb_id.nil? }
ys_end = [ Date.new(2026, 9, 30), ago.call(30) ].min
ys_marathon = challenge.call("Ys Marathon 2026",
  description: "Clear any three Ys games before the end of September.",
  challenge_format: "pool", schedule: "always_open", ends_on: ys_end, ended_at: noon.call(ys_end + 1),
  pool_optional_target: 3, created_at: noon.call(ys_end - 180))
ChallengePoolFranchise.create!(challenge_id: ys_marathon.id, franchise_id: GamedbFranchise.find_by!(name: "Ys").franchise_id)
ys_runs = roster.values_at(4, 8, 12, 16, 19, 21).each_with_index.map do |user, index|
  started = ys_end - 170 + (index * 10)
  past = run.call(ys_marathon, user, started)
  ys.sample(index.odd? ? 3 : 1, random: rng).each_with_index { |game, offset| complete.call(user, game, started + 20 + (offset * 30)) }
  refresh.call(user, on: ys_end)
  past
end
expire.call(ys_runs, ys_end + 1)

# --- Secret Santa (Assignment) ------------------------------------------------
santa = challenge.call("Secret Santa",
  description: "Sign up, get drawn a member, and pick them a game from their backlog. Play yours once it is revealed.",
  challenge_format: "assignment", schedule: "always_open", signup_cutoff_month: 12, signup_cutoff_day: 1,
  pick_deadline_month: 12, pick_deadline_day: 15, reveal_month: 12, reveal_day: 25,
  created_at: noon.call(Date.new(today.year - 3, 6, 1)))
calendar = Challenges::Formats::Assignment.load(santa)
current_year = calendar.year_on(today)

edition = lambda do |year, phase|
  ChallengeEdition.create!(challenge_id: santa.id, phase: phase, **calendar.edition(year).to_h)
end

drawn = lambda do |record, santas|
  circle = Challenges::Draw.circle(santas.map(&:user_id), random: rng)
  picks = rpgs.sample(santas.size, random: rng)
  santas.each_with_index do |user, index|
    ChallengeEditionSignup.create!(edition_id: record.id, user_id: user.user_id,
      signed_up_at: noon.call(record.signup_opens_on + 30 + index), recipient_user_id: circle.fetch(user.user_id),
      picked_game_id: picks[index].game_id, picked_at: noon.call(record.pick_deadline_on - 1 - (index % 10)),
      picked_randomly: index == santas.size - 1)
  end
  santas.each do |user|
    run.call(santa, user, record.signup_cutoff_on, edition: record)
  end
  record.update!(drawn_at: noon.call(record.signup_cutoff_on), picks_closed_at: noon.call(record.pick_deadline_on))
  # Half the recipients play their gift.
  ChallengeEditionSignup.where(edition_id: record.id).order(:id).each_with_index do |signup, index|
    next unless index.even?

    recipient = members.values.find { |user| user.user_id == signup.recipient_user_id }
    game = GamedbGame.find(signup.picked_game_id)
    complete.call(recipient, game, record.reveal_on + 20 + (index * 9))
  end
end

if current_year - 2 >= santa.created_at.year
  old = edition.call(current_year - 2, "revealed")
  drawn.call(old, roster.first(10))
  old.runs.each { |past| refresh.call(past.user, on: old.ends_on - 1) }
  expire.call(old.runs.to_a, old.ends_on)
  old.update!(phase: "ended")
end

last = edition.call(current_year - 1, "revealed")
drawn.call(last, roster.values_at(*(2..13).to_a))
# The member left out for a short backlog.
ChallengeEditionSignup.create!(edition_id: last.id, user_id: members.fetch("random_encounter").user_id,
  signed_up_at: noon.call(last.signup_cutoff_on - 2), left_out_at: noon.call(last.signup_cutoff_on))

upcoming = edition.call(current_year, "signup")
roster.first(12).each_with_index do |user, index|
  signed = [ upcoming.signup_opens_on + 300 + (index * 3), today ].min
  ChallengeEditionSignup.create!(edition_id: upcoming.id, user_id: user.user_id, signed_up_at: noon.call(signed))
end

# --- Dragon Quest Spring (upcoming Seasonal Pool) -----------------------------
dq_spring = challenge.call("Dragon Quest Spring",
  description: "Opens in March: clear any two Dragon Quest games before June.",
  challenge_format: "pool", schedule: "seasonal", season_start_month: 3, season_start_day: 1,
  season_end_month: 5, season_end_day: 31, pool_optional_target: 2, host_user_id: members.fetch("jrpg_janet").user_id,
  created_at: noon.call(ago.call(5)))
ChallengePoolFranchise.create!(challenge_id: dq_spring.id, franchise_id: GamedbFranchise.find_by!(name: "Dragon Quest").franchise_id)

# --- A hidden staff draft ------------------------------------------------------
draft = challenge.call("Staff draft: Soulslike Gauntlet",
  description: "Not announced yet. Core picks still being argued about.",
  challenge_format: "pool", schedule: "always_open", hidden: true, created_at: noon.call(ago.call(2)))
pool_games.call(draft, core: (rpgs + non_rpgs).select { |game| game.title.match?(/souls|elden|bloodborne|sekiro|lies of p|lords of the fallen/i) }.first(4).presence || rpgs.last(2))

# --- this season's Runs, then every member's Runs up to today -----------------
later.each(&:call)
roster.each { |user| refresh.call(user) }

runs = ChallengeRun.where(challenge_id: owned.select(:id))
puts "  #{owned.count} challenges, #{runs.count} runs (#{runs.group(:status).count.sort.to_h}), " \
     "#{ChallengeRunEntry.where(run_id: runs.select(:id)).count} entries, " \
     "#{ChallengeEdition.where(challenge_id: santa.id).count} Secret Santa editions, " \
     "#{ChallengePoolProposal.where(challenge_id: owned.select(:id)).count} proposals"
