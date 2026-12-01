# frozen_string_literal: true

module Themes
  # What staff see of every Theme on the Staff desk's Themes tool (spec
  # api#530, ticket api#531): its key and name, whether it is the club
  # default, whether it is released and by whom and when, and how many
  # Members have chosen it (active Members' stored Theme, whether or not they
  # can use it now; bots and those who left the server are not counted).
  #
  # The club default always reads as released; it has a release's who and
  # when only when it has a row (the seed's, by "system").
  class StaffList
    # Every Theme in list order.
    def entries = build(Themes.all)

    # One Theme's entry.
    def entry_for(key) = build([ Themes.fetch(key) ]).first

    private

    def build(themes)
      keys = themes.map(&:key)
      releases = ThemeRelease.where(theme_key: keys).index_by(&:theme_key)
      counts = RpgClubUser.active.where(theme: keys).group(:theme).count
      names = Features::StaffList.display_names(releases.values.map(&:released_by) - [ ThemeRelease::SYSTEM ])

      themes.map do |theme|
        release = releases[theme.key]
        {
          key: theme.key,
          name: theme.name,
          default: theme.default?,
          released: theme.default? || release.present?,
          released_by: release&.released_by,
          released_by_name: release && names[release.released_by],
          released_at: release&.released_at,
          chosen_count: counts.fetch(theme.key, 0)
        }
      end
    end
  end
end
