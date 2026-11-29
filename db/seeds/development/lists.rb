# frozen_string_literal: true

# Game Lists on real games: two club lists (no owner), member lists in every
# sort order, and one private list. None feeds a Challenge here;
# challenges.rb links its own. A list is found by owner and name, and its
# entries are rewritten to match, so a re-run leaves the same lists.
puts "Seeding game lists..."

rng = DevSeed.rng("lists")
top_rated = ->(games) { games.sort_by { |game| [ -game.total_rating.to_f, game.game_id ] } }
franchise_mainline = lambda do |name|
  franchise = GamedbFranchise.find_by!(name: name)
  GamedbGame.where(game_id: Franchises::Progress.mainline_game_ids(franchise.franchise_id))
    .order(:initial_release_date).to_a
end
completed_by = lambda do |username|
  GamedbGame.where(game_id: UserGameCompletion.where(user_id: DevSeed.member(username).user_id).select(:gamedb_game_id))
    .order(:title).to_a
end

lists = [
  { owner: nil, name: "Club Hall of Fame", sort: "ranked",
    description: "The games the club keeps coming back to.", games: top_rated.call(DevSeed.rpgs).first(15) },
  { owner: nil, name: "Short games for a busy month", sort: "alphabetical",
    description: "Under twenty hours, roughly.", games: DevSeed.non_rpgs.sample(10, random: rng) },
  { owner: "dev_admin", name: "Final Fantasy, ranked", sort: "ranked",
    description: "Fight me in the thread.", games: franchise_mainline.call("Final Fantasy").shuffle(random: rng) },
  { owner: "dev_admin", name: "Maybe someday", sort: "added", visibility: "private",
    games: DevSeed.released.sample(8, random: rng) },
  { owner: "party_member", name: "Best soundtracks", sort: "ranked",
    description: "Put these on while working.", games: DevSeed.rpgs.sample(12, random: rng) },
  { owner: "party_member", name: "Comfort games", sort: "alphabetical",
    games: completed_by.call("party_member").first(8) },
  { owner: "jrpg_janet", name: "Trails in release order", sort: "added",
    description: "Where to start, and in what order.", games: franchise_mainline.call("The Legend of Heroes (Trails)") },
  { owner: "lore_reader", name: "Best stories", sort: "ranked",
    games: top_rated.call(completed_by.call("lore_reader")).first(10) },
  { owner: "crpg_carl", name: "Upcoming and hyped", sort: "added",
    description: "Release dates I'm watching.", games: DevSeed.upcoming }
]

notes = [ "Start here.", "Underrated.", "The ending!", nil, nil, nil ]

lists.each do |spec|
  owner_id = spec[:owner] && DevSeed.member(spec[:owner]).user_id
  list = GameList.find_or_initialize_by(owner_user_id: owner_id, name: spec.fetch(:name))
  list.update!(description: spec[:description], sort: spec.fetch(:sort), visibility: spec.fetch(:visibility, "members"))

  games = spec.fetch(:games).uniq
  list.entries.where.not(game_id: games.map(&:game_id)).delete_all
  games.each_with_index do |game, index|
    entry = GameListEntry.find_or_initialize_by(game_list_id: list.id, game_id: game.game_id)
    entry.assign_attributes(position: index + 1, note: notes.sample(random: rng))
    entry.save! if entry.changed?
  end
end

puts "  #{GameList.count} lists, #{GameListEntry.count} entries"
