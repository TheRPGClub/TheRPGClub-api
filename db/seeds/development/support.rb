# frozen_string_literal: true

# Shared lookups for the development seed files. Every file reads members and
# games through here so they all agree on the cast and the catalogue.
module DevSeed
  # The 1000000000000000xx id block marks a seeded account, so seed files can
  # leave real Discord accounts a local bot synced alone.
  USER_ID_PATTERN = "1000000000000000__"
  GAMES_FILE = Rails.root.join("db/seeds/development/games.json")
  RPG_GENRE = "Role-playing (RPG)"
  # The note on the Completions challenges.rb writes so its Runs have entries.
  CHALLENGE_COMPLETION_NOTE = "Seeded for Challenges"

  module_function

  # A Random seeded by name: a file asking for rng("reviews") gets the same
  # draws on every run, so re-seeding writes the same rows.
  def rng(name) = Random.new(Zlib.crc32(name.to_s))

  def members
    @members ||= RpgClubUser.where("user_id LIKE ?", USER_ID_PATTERN).order(:user_id).index_by(&:username)
  end

  def member(username) = members.fetch(username)

  def admin = member("dev_admin")

  def snapshot
    @snapshot ||= JSON.parse(GAMES_FILE.read).fetch("games")
  end

  # Every seeded game, in snapshot order, with images preloaded.
  def games
    @games ||= GamedbGame.where(igdb_id: snapshot.map { |game| game.fetch("igdb_id") })
      .includes(:images, :platforms, :genres).order(:igdb_id).to_a
  end

  def game(slug) = games.find { |game| game.slug == slug } || raise(KeyError, "no seeded game #{slug.inspect}")

  def released = games.select { |game| game.initial_release_date && game.initial_release_date <= Time.current }

  # RPGs feed GOTM; everything else feeds Non-RPG GOTM.
  def rpgs = released.select { |game| game.genres.any? { |genre| genre.name == RPG_GENRE } }
  def non_rpgs = released.reject { |game| game.genres.any? { |genre| genre.name == RPG_GENRE } }

  def upcoming = games.reject { |game| released.include?(game) }

  def franchise_games(name)
    GamedbFranchise.find_by!(name: name).games.where(game_id: games.map(&:game_id)).order(:initial_release_date).to_a
  end

  def reset!
    @members = @games = nil
  end
end
