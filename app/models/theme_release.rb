# frozen_string_literal: true

# A Released Theme's release (spec api#530, ticket api#531; docs/adr/0018):
# one row per released Theme key, recording who released it ("system" for the
# seed, else the staff member's Discord user id) and when. Only the latest
# release is kept; unreleasing deletes the row. Read releases through
# Themes.released_keys, which ignores a row whose key left the code list and
# always counts the club default, and change them only with Themes.release!.
class ThemeRelease < ApplicationRecord
  # Who `released_by` names when no member released it: the seed.
  SYSTEM = "system"
end
