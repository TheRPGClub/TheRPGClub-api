# frozen_string_literal: true

# GOTY Votes for local development (spec api#471, api#481): last year's vote
# finished, with its three Awards decided, and this year's waiting upcoming,
# so /goty shows results and the Year So Far pre-season.
#
# GOTM and NR-GOTM of the Year take their candidates from the year's round
# winners (voting.rb must run first); Game of the Year from members'
# nominations of games first released that year (Goty::Eligibility). The
# decided year is rebuilt from scratch on every run and decided through
# Goty::Decide, so the winners, ties and runoffs follow the real rules. An
# Award the vote leaves tied is settled by an admin pick.
zone = Voting::Schedule::TIME_ZONE
now = Time.current

# The latest year whose vote has already closed on the default schedule
# (last year, or the year before during January).
year = now.year - 1
year -= 1 if Goty::Schedule.voting_closes_at(Goty::Schedule.voting_opens_at(year)) > now

puts "Seeding GOTY Votes (#{year} decided, #{now.year} upcoming)..."

rng = DevSeed.rng("goty-#{year}")
members = DevSeed.members.values

[ GotyBallotVote, GotyCandidate, GotyNomination, GotyWinner ].each { |model| model.where(year: year).delete_all }
VotingEvent.where(goty_year: year).delete_all
GotyVote.where(year: year).delete_all

vote = GotyVote.create!(year: year)
opens = vote.voting_opens_at
closes = vote.voting_closes_at

# Up to Goty::Nominate::CAP nominations each, from games first released in
# the year, during the January nomination window.
eligible = Goty::Eligibility.check_all(DevSeed.games.map(&:game_id), year).values.select(&:eligible?).map(&:game_id)
raise "no seeded game was first released in #{year}; refresh games.json" if eligible.empty?

window = (opens - vote.nominations_open_at).to_i
members.each do |member|
  eligible.sample(rng.rand(0..Goty::Nominate::CAP), random: rng).each do |game_id|
    GotyNomination.create!(year: year, user_id: member.user_id, gamedb_game_id: game_id,
      nominated_at: vote.nominations_open_at + rng.rand(window).seconds)
  end
end

Goty::FreezeCandidates.call(vote, now: opens)

# Ballots: every member votes in each Award up to its cap, half the field.
Goty::AWARDS.each_key do |award|
  candidates = GotyCandidate.where(year: year, award: award).order(:position).pluck(:gamedb_game_id)
  next if candidates.size < 2

  cap = Voting::CastRules.cap(candidates.size)
  members.each_with_index do |member, index|
    candidates.sample(1 + rng.rand(cap), random: rng).each do |game_id|
      GotyBallotVote.create!(year: year, award: award, runoff: false, user_id: member.user_id,
        gamedb_game_id: game_id, voted_at: opens + (index * 37).minutes)
    end
  end
end

Goty::Decide.close!(vote, now: closes + 1.minute)
vote.reload
vote.pending_ties.each do |award, tied|
  Goty::Decide.resolve_tie!(vote, award: award, gamedb_game_id: tied.min, now: vote.runoff_opens_at + 1.hour)
  vote.reload
end
raise "GOTY Vote #{year} did not decide" if vote.decided_at.nil?

# This year's vote, on the default schedule: upcoming until January.
GotyVote.ensure!(now.year)

winners = GotyWinner.where(year: year).includes(:game).map { |winner| "#{winner.award}: #{winner.game.title} (#{winner.decided_by})" }
puts "  #{year}: #{GotyNomination.where(year: year).count} nominations, #{GotyCandidate.where(year: year).count} candidates, " \
     "#{GotyBallotVote.where(year: year).count} ballots"
puts "  winners: #{winners.join('; ')}"
puts "  current: #{GotyVote.current&.year.inspect} (#{GotyVote.current&.phase}) as of #{now.in_time_zone(zone).to_date}"
