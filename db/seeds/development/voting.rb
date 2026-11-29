# frozen_string_literal: true

# GOTM / Non-RPG GOTM history for local development: two years of decided
# monthly rounds (nominations, ballots, winners) and the current round, so
# /gotm, the Round Pages and the GOTY ballots have something to show.
#
# Fields are drawn from the real seeded games with DevSeed.rng — RPGs for
# GOTM, everything else for NR-GOTM — and a game that has won is never
# nominated again. Re-running rewrites each round's seeded rows the same way.
#
# The endpoints under gotm_entries/:round and nr_gotm_entries/:round are
# gated on round state (VotingRound): Voting::CastVote needs an open window,
# VotesController hides voter identities until the round has ended, and
# NominationsController lets a member write only while
# VotingRound.nominations_open_for?. A round's nominations close the moment
# its vote opens, so the current round sits in one phase:
#
#   SEED_VOTING_PHASE=voting      (default) its window is open now: cast
#                                 votes, read the anonymous tally, watch the
#                                 cap evict your oldest vote.
#   SEED_VOTING_PHASE=nominating  its vote opens in five days, so its
#                                 nominations are open and it has no ballots.
#
# The bot's legacy bot_voting_info rows are written too, one per round.
phase = ENV.fetch("SEED_VOTING_PHASE", "voting")
unless %w[voting nominating].include?(phase)
  raise ArgumentError, %(SEED_VOTING_PHASE must be "voting" or "nominating", got #{phase.inspect})
end

history_rounds = 24
current_round = history_rounds + 1

puts "Seeding GOTM voting history (#{history_rounds} decided rounds, SEED_VOTING_PHASE=#{phase})..."

members = DevSeed.members.values
member_ids = members.map(&:user_id)
zone = Voting::Schedule::TIME_ZONE

# The bot opens each vote on the last Friday of the month at noon Eastern
# (Voting::Schedule.next_opens_at); the round then wins the following month.
last_friday_of = lambda do |month_start|
  day = month_start.end_of_month
  day -= 1 until day.wday == Voting::Schedule::FRIDAY
  day.in_time_zone(zone).change(hour: Voting::Schedule::VOTE_HOUR)
end

this_month = Time.current.in_time_zone(zone).to_date.beginning_of_month
rounds = (1..history_rounds).to_h do |round_number|
  opens = last_friday_of.call(this_month << (current_round - round_number))
  # Round 1 leaves bot_voting_info.vote_ends_at NULL so the bot's default
  # Friday -> Sunday rule is exercised; every fifth round was extended a day.
  ends = if round_number == 1 then nil
  elsif (round_number % 5).zero? then Voting::Schedule.default_closes_at(opens) + 1.day
  end
  [ round_number, { opens: opens, ends: ends, finished: true } ]
end
current_opens = phase == "voting" ? 2.days.ago : 5.days.from_now
rounds[current_round] = { opens: current_opens, ends: current_opens + 6.days, finished: false }

# Nothing lives past the current round: deciding a round schedules the next.
[ GotmNomination, NrGotmNomination, GotmVote, NrGotmVote, GotmEntry, NrGotmEntry, BotVotingInfo ].each do |model|
  model.where("round_number > ?", current_round).delete_all
end
VotingRound.where("round_number > ?", current_round).delete_all

rounds.each do |round_number, window|
  BotVotingInfo.where(round_number: round_number).delete_all
  BotVotingInfo.create!(
    round_number: round_number,
    next_vote_at: window.fetch(:opens),
    vote_ends_at: window.fetch(:ends),
    nomination_list_id: 1_400_000_000_000_000_000 + round_number,
    five_day_reminder_sent: window.fetch(:finished) || phase == "voting",
    one_day_reminder_sent: window.fetch(:finished) || phase == "voting"
  )

  # Attributes set directly rather than through VotingRound#decide!, which
  # would schedule the next round.
  closes = window.fetch(:ends) || Voting::Schedule.default_closes_at(window.fetch(:opens))
  VotingRound.find_or_initialize_by(round_number: round_number).update!(
    voting_opens_at: window.fetch(:opens),
    voting_closes_at: closes,
    closed_at: window.fetch(:finished) ? closes : nil,
    decided_at: window.fetch(:finished) ? closes : nil,
    month_year: Voting::Schedule.month_label(window.fetch(:opens)),
    runoff_opens_at: nil, runoff_closes_at: nil, runoff_closed_at: nil,
    pending_ties: {}, runoff_ties: {}
  )
end

reasons = [
  "Short enough to finish inside a month.",
  "The soundtrack alone is worth it.",
  "Been sitting in my backlog for years.",
  "On sale everywhere right now.",
  "Re-nominating until it wins.",
  "Perfect for a slow month.",
  "Party banter carries the whole thing.",
  "Combat system nobody talks about enough.",
  "A classic most of us never finished.",
  "Great on handheld, great on PC.",
  "The first act is slow, the rest is not.",
  "I want to argue about the ending with someone.",
  "Best reviewed thing nobody here has played.",
  "Third time is the charm.",
  "It deserves a club playthrough.",
  "Grab a friend for this one.",
  "Twenty minutes a night, tops.",
  "Every run plays out differently.",
  nil
].freeze

# One category's whole history. Each round: a field of distinct games from
# `pool` that have not won before, one per nominator; ballots from every
# member (the current round leaves the last two without one, so a dev
# logging in as them has the full cap to spend); then the top `slots` by
# votes win, ties broken by nomination order, as the bot announces them.
seed_category = lambda do |label, nomination_model, vote_model, entry_model, pool, field_size, slots_for|
  rng = DevSeed.rng("voting-#{label}")
  won = Set.new

  rounds.each do |round_number, window|
    opens = window.fetch(:opens)
    finished = window.fetch(:finished)

    # Rewrite the round's seeded rows; real bot-synced accounts are left alone.
    vote_model.where(round_number: round_number, user_id: member_ids).delete_all
    nomination_model.where(round_number: round_number, user_id: member_ids).delete_all

    size = rng.rand(field_size)
    nominators = members.sample(size, random: rng)
    games = pool.select { |game| game.initial_release_date < opens && !won.include?(game.game_id) }.sample(size, random: rng)
    nominated_until = [ opens, Time.current ].min
    nominations = nominators.zip(games).each_with_index.map do |(member, game), index|
      nomination_model.create!(
        round_number: round_number, user_id: member.user_id, gamedb_game_id: game.game_id,
        reason: reasons[rng.rand(reasons.size)],
        nominated_at: nominated_until - (size - index).days + rng.rand(0..600).minutes
      )
    end

    # gotm_nominations.gamedb_game_id is nullable (unlike NR-GOTM): a
    # game-less row in the current round is what makes CastVote raise
    # NominationMissingGameError (422 nomination_missing_game).
    if !finished && nomination_model == GotmNomination
      placeholder = (members - nominators).first
      nomination_model.create!(round_number: round_number, user_id: placeholder.user_id, gamedb_game_id: nil,
        reason: "Placeholder, still deciding.", nominated_at: nominated_until - 1.hour)
    end

    next unless finished || phase == "voting"

    cap = Voting::CastRules.cap(nominations.size)
    voters = finished ? members : members.first(members.size - 2)
    voters.each_with_index do |voter, index|
      nominations.sample(1 + rng.rand(cap), random: rng).each_with_index do |nomination, offset|
        vote_model.create!(
          round_number: round_number, user_id: voter.user_id, runoff: false,
          nomination_id: nomination.nomination_id, gamedb_game_id: nomination.gamedb_game_id,
          voted_at: opens + (index * 90).minutes + (offset * 5).minutes
        )
      end
    end
    next unless finished

    counts = vote_model.where(round_number: round_number, runoff: false).group(:nomination_id).count
    winners = nominations.sort_by { |nomination| [ -counts.fetch(nomination.nomination_id, 0), nomination.nomination_id ] }
      .first(slots_for.call(round_number))
    entry_model.where(round_number: round_number).where("game_index > ?", winners.size).delete_all
    winners.each_with_index do |nomination, index|
      entry_model.find_or_initialize_by(round_number: round_number, game_index: index + 1).update!(
        gamedb_game_id: nomination.gamedb_game_id,
        month_year: Voting::Schedule.month_label(opens),
        reddit_url: "https://old.reddit.com/r/therpgclub/comments/seed#{round_number}#{index + 1}",
        voting_results_message_id: format("15%016d", (round_number * 10) + index + 1)
      )
      won << nomination.gamedb_game_id
    end
  end

  # A game that won a round must never be nominated in a later one.
  entry_model.pluck(:round_number, :gamedb_game_id).each do |won_round, game_id|
    later = nomination_model.where(gamedb_game_id: game_id).where("round_number > ?", won_round)
    raise "#{label}: game #{game_id} won round #{won_round} but is nominated again later" if later.exists?
  end
end

# Every eighth round recorded two GOTM winners; the club ran a tie that month.
seed_category.call("GOTM", GotmNomination, GotmVote, GotmEntry, DevSeed.rpgs, 10..16,
  ->(round) { (round % 8) == 2 ? 2 : 1 })
seed_category.call("NR-GOTM", NrGotmNomination, NrGotmVote, NrGotmEntry, DevSeed.non_rpgs, 5..8, ->(_round) { 1 })

current = VotingRound.current
raise "the current voting round is #{current&.round_number.inspect}, not #{current_round}" unless current&.round_number == current_round

puts "  #{GotmEntry.count} GOTM / #{NrGotmEntry.count} NR-GOTM winners, " \
     "#{GotmNomination.count} / #{NrGotmNomination.count} nominations, #{GotmVote.count} / #{NrGotmVote.count} votes"
puts "  round #{current_round} (#{current.month_year}): #{current.phase}, vote #{current.voting_opens_at.iso8601} -> " \
     "#{current.voting_closes_at.iso8601}, GOTM cap #{Voting::CastVote.cap_for(GotmNomination, current_round)}"
