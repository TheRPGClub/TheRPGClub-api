# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261130120000_create_theme_releases.rb")

# Moving Theme releases out of code changes nothing anyone sees: the
# migration releases the two Themes the code list marked released, Monthly
# Issue and Frutiger Aero, as "system" (spec api#530). The test database is
# loaded from schema.rb, so this drops the table and runs the migration
# against it directly; the example's transaction puts it back.
RSpec.describe CreateThemeReleases do
  def migrate(direction)
    ActiveRecord::Migration.suppress_messages { described_class.new.migrate(direction) }
    ThemeRelease.reset_column_information
  end

  before { migrate(:down) }

  it "releases Monthly Issue and Frutiger Aero as system" do
    migrate(:up)

    expect(ThemeRelease.pluck(:theme_key, :released_by)).to contain_exactly(
      [ "monthly-issue", "system" ], [ "aero", "system" ]
    )
    expect(ThemeRelease.where(released_at: nil)).to be_empty
  end

  it "leaves every Theme in the code list released, so Members see no change" do
    migrate(:up)

    expect(Themes.released_keys).to eq(Themes.keys.to_set)
  end

  it "allows one release per Theme" do
    migrate(:up)

    expect { ThemeRelease.create!(theme_key: "aero", released_by: "1", released_at: Time.current) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end
end
