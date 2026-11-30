# frozen_string_literal: true

# The website's Themes (GLOSSARY.md "Theme", "Released Theme"; spec api#523;
# docs/adr/0017, docs/adr/0018): the looks a Member may choose.
#
# The API owns this list, in code, as it owns Pinned Pages (docs/adr/0012);
# the website's themes/registry.ts maps each key to its stylesheet and is
# tested against these keys. Adding a Theme means an API release; it starts
# unreleased. Whether a Theme is released is set by staff and stored as a
# ThemeRelease (spec api#530); the club default is always released.
#
# A Member's stored Theme is RpgClubUser#theme, NULL to follow DEFAULT. Who
# may choose which Theme is decided by Themes::Choice; staff release Themes
# with Themes.release! and see them through Themes::StaffList.
module Themes
  # The club's default Theme: visitors, Members who never chose, and anyone
  # whose stored Theme is unavailable to them see it. Always released and
  # always available.
  DEFAULT = "monthly-issue"

  # A release change the API refuses (422): unreleasing the club default.
  class Invalid < StandardError; end

  Theme = Data.define(:key, :name) do
    def default? = key == DEFAULT
  end

  LIST = [
    Theme.new(key: "monthly-issue", name: "Monthly Issue"),
    Theme.new(key: "aero", name: "Frutiger Aero")
  ].freeze

  BY_KEY = LIST.index_by(&:key).freeze

  def self.all = LIST

  def self.keys = BY_KEY.keys

  def self.known?(key) = key.is_a?(String) && BY_KEY.key?(key)

  def self.fetch(key) = BY_KEY.fetch(key)

  # The keys of the Released Themes in the code list, read fresh so a release
  # reaches every request at once: the club default, plus every Theme with a
  # release. A release whose Theme left the code list is ignored.
  def self.released_keys
    ([ DEFAULT ] + ThemeRelease.where(theme_key: keys).pluck(:theme_key)).to_set
  end

  # Releases (`released` true) or unreleases Theme `key`, `by` the staff
  # member's Discord user id. Returns whether anything changed: releasing a
  # released Theme keeps its release (who and when), and unreleasing an
  # unreleased one does nothing. Every Member's stored choice is kept.
  # Raises KeyError for a key not in the code list and Themes::Invalid for
  # unreleasing the club default, which is always released.
  #
  # Safe when two staff members change the same Theme at once: a release is
  # inserted with ON CONFLICT DO NOTHING and an unrelease is one DELETE.
  def self.release!(key, released, by:)
    key = fetch(key).key
    if released
      return false if key == DEFAULT

      ThemeRelease.insert_all([ { theme_key: key, released_by: by.to_s, released_at: Time.current } ],
        unique_by: :theme_key, returning: [ :theme_key ]).any?
    else
      raise Invalid, "the club default Theme is always released" if key == DEFAULT

      ThemeRelease.where(theme_key: key).delete_all.positive?
    end
  end
end
