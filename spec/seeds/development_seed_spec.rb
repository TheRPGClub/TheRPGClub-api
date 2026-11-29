# frozen_string_literal: true

require "rails_helper"

# The development seed (db/seeds/development.rb) only runs in development, so
# nothing else notices when a migration breaks it. Load it here against the
# test database: it must finish, give every seeded game its real cover, and
# write nothing new on a second run.
RSpec.describe "development seed" do
  def load_seed
    DevSeed.reset! if defined?(DevSeed)
    Bullet.enable = false
    # The seed files define top-level constants, so a second load redefines them.
    silence_warnings { silence_stream($stdout) { load Rails.root.join("db/seeds/development.rb") } }
  ensure
    Bullet.enable = true
  end

  def silence_stream(stream)
    original = stream.dup
    stream.reopen(File::NULL)
    yield
  ensure
    stream.reopen(original)
  end

  def counts
    ApplicationRecord.connection.tables.sort.to_h do |table|
      [ table, ApplicationRecord.connection.select_value("SELECT COUNT(*) FROM #{ApplicationRecord.connection.quote_table_name(table)}") ]
    end
  end

  it "seeds real games with covers and is repeatable", :aggregate_failures do
    load_seed
    first = counts

    snapshot = DevSeed.snapshot
    expect(GamedbGame.count).to eq(snapshot.size)
    with_cover = snapshot.count { |game| game.fetch("images").any? { |image| image.fetch("kind") == "cover" } }
    expect(GamedbGameImage.where(kind: "cover").distinct.count(:game_id)).to eq(with_cover)
    expect(DevSeed.members.size).to eq(24)

    load_seed
    expect(counts.reject { |table, count| first[table] == count }).to be_empty
  end
end
