# frozen_string_literal: true

# Development data: real games from prod GameDB (with their real covers) and a
# fake club around them. Each file below seeds one area and can be re-run; a
# database that still holds the old made-up games needs
#   bin/rails db:seed:replant
#
# Refresh the games with script/dev_seed/snapshot.sh.
require_relative "development/support"

puts "Seeding development data..."

%w[
  games
  members
  shelves
  voting
  goty
  reviews
  lists
  challenges
  community
].each do |file|
  load Rails.root.join("db/seeds/development/#{file}.rb")
end

puts "Seeded #{RpgClubUser.count} users and #{GamedbGame.count} games."
