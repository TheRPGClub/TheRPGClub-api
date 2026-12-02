# frozen_string_literal: true

module Libraries
  # One Platform's or Company's Library (GLOSSARY.md "Library"): its entries
  # as Libraries::Entries dates them, and the game ids each reader needs.
  #
  #   library = Libraries::Library.platform(ps2)
  #   library = Libraries::Library.company(from_software, role: "all")
  #   library.game_ids      # the games counted: out already, not Add-ons
  #   library.platform_id   # the Platform to count strictly on; nil for a Company
  class Library
    attr_reader :holder, :role, :today

    def self.platform(platform, today: ClubDay.today)
      new(platform, Entries.platforms([ platform.platform_id ], today: today), today: today)
    end

    def self.company(company, role: Entries::DEFAULT_ROLE, today: ClubDay.today)
      new(company, Entries.companies([ company.company_id ], role: role, today: today), today: today)
    end

    def initialize(holder, entries, today:)
      @holder = holder
      @entries_query = entries
      @role = entries.role
      @today = today
    end

    def kind = @entries_query.kind

    def platform? = kind == :platform

    def platform_id = platform? ? holder.platform_id : nil

    # Every game in the Library, Add-ons and Upcoming ones included, as
    # Libraries::Entries::Entry.
    def entries = @entries ||= @entries_query.to_a

    def entry(game_id) = entries_by_game[game_id]

    # The games that count: out already and not Add-ons.
    def game_ids = entries.select(&:counted?).map(&:game_id)

    # Games (not Add-ons) with no known date or a future one.
    def upcoming_game_ids = entries.select { |entry| entry.upcoming && !entry.add_on }.map(&:game_id)

    def add_on_ids = entries.select(&:add_on).map(&:game_id)

    private

    def entries_by_game = @entries_by_game ||= entries.index_by(&:game_id)
  end
end
