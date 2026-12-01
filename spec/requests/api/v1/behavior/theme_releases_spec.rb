# frozen_string_literal: true

require "rails_helper"

# Staff release Themes (spec api#530, ticket api#531; docs/adr/0018): Admins
# and Superadmins list every Theme in the code list with its release and how
# many Members chose it, and release or unrelease a Theme by key. The club
# default is always released.
RSpec::Matchers.define_negated_matcher :not_change, :change

RSpec.describe "staff Theme releases", type: :request do
  let(:admin) { create(:user, role_admin: true, global_name: "Ada") }
  let(:member) { create(:user, role_member: true) }

  def release(key, by: "system", at: Time.current)
    ThemeRelease.create!(theme_key: key, released_by: by, released_at: at)
  end

  def entry(key)
    json.fetch("data").find { |theme| theme["key"] == key }
  end

  def set_released(key, released, headers: auth_headers_for(admin))
    patch "/api/v1/theme_releases/#{key}", params: { data: { released: released } }, headers: headers, as: :json
  end

  describe "GET /api/v1/theme_releases" do
    it "lists every Theme in list order with its release and how many Members chose it" do
      released_at = Time.zone.parse("2026-11-30 12:00:00")
      release("aero", by: admin.user_id, at: released_at)
      create_list(:user, 2, role_member: true, theme: "aero")
      create(:user, role_member: true, theme: "monthly-issue")

      get "/api/v1/theme_releases", headers: auth_headers_for(admin)

      expect(response).to have_http_status(:ok)
      expect(json.fetch("data").map { |theme| theme["key"] }).to eq(%w[monthly-issue aero])
      expect(entry("aero")).to eq(
        "key" => "aero", "name" => "Frutiger Aero", "default" => false, "released" => true,
        "released_by" => admin.user_id, "released_by_name" => "Ada",
        "released_at" => released_at.as_json, "chosen_count" => 2
      )
      expect(entry("monthly-issue")).to include("default" => true, "released" => true, "chosen_count" => 1)
    end

    it "shows a Theme with no release as unreleased" do
      get "/api/v1/theme_releases", headers: auth_headers_for(admin)

      expect(entry("aero")).to include(
        "released" => false, "released_by" => nil, "released_by_name" => nil, "released_at" => nil, "chosen_count" => 0
      )
    end

    it "always shows the club default as released, naming the seed as system" do
      get "/api/v1/theme_releases", headers: auth_headers_for(admin)
      expect(entry("monthly-issue")).to include("released" => true, "released_by" => nil, "released_at" => nil)

      release("monthly-issue")
      get "/api/v1/theme_releases", headers: auth_headers_for(admin)
      expect(entry("monthly-issue")).to include("released" => true, "released_by" => "system", "released_by_name" => nil)
    end

    it "counts a Member's stored choice even while they cannot use it" do
      set_feature_flag("themes", "off")
      create(:user, role_member: true, theme: "aero")

      get "/api/v1/theme_releases", headers: auth_headers_for(admin)

      expect(entry("aero")).to include("released" => false, "chosen_count" => 1)
    end

    it "counts only active Members, not bots or those who left the server" do
      create(:user, role_member: true, theme: "aero")
      create(:user, is_bot: true, theme: "aero")
      create(:user, role_member: true, theme: "aero", server_left_at: 1.day.ago)

      get "/api/v1/theme_releases", headers: auth_headers_for(admin)

      expect(entry("aero")).to include("chosen_count" => 1)
    end

    it "ignores a release whose Theme left the code list" do
      release("vaporwave")

      get "/api/v1/theme_releases", headers: auth_headers_for(admin)

      expect(json.fetch("data").map { |theme| theme["key"] }).to eq(%w[monthly-issue aero])
    end

    it "is for Admins and Superadmins; Moderators, members and the service token get 403" do
      moderator = create(:user, role_moderator: true)

      get "/api/v1/theme_releases", headers: auth_headers_for(member, is_dev: true)
      expect(response).to have_http_status(:ok)

      [ auth_headers_for(moderator), auth_headers_for(member), service_headers ].each do |headers|
        get "/api/v1/theme_releases", headers: headers
        expect(response).to have_http_status(:forbidden)
        expect(json).to eq("error" => "forbidden")
      end
    end

    it "needs a sign-in" do
      get "/api/v1/theme_releases"

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "PATCH /api/v1/theme_releases/:key" do
    it "releases a Theme, recording who and when, and answers with its entry" do
      before = Time.current
      set_released("aero", true)

      expect(response).to have_http_status(:ok)
      expect(json.fetch("meta")).to eq("changed" => true)
      expect(json.fetch("data")).to include(
        "key" => "aero", "released" => true, "released_by" => admin.user_id, "released_by_name" => "Ada"
      )
      expect(Time.zone.parse(json.dig("data", "released_at"))).to be_between(before.floor(3), Time.current)

      get "/api/v1/theme_releases", headers: auth_headers_for(admin)
      expect(entry("aero")).to include("released" => true, "released_by" => admin.user_id)
    end

    it "lets a Superadmin release a Theme" do
      set_released("aero", true, headers: auth_headers_for(member, is_dev: true))

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "released_by")).to eq(member.user_id)
    end

    it "unreleases a Theme, removing the release and keeping every Member's choice" do
      release("aero", by: admin.user_id)
      chooser = create(:user, role_member: true, theme: "aero")

      set_released("aero", false)

      expect(response).to have_http_status(:ok)
      expect(json.fetch("meta")).to eq("changed" => true)
      expect(json.fetch("data")).to include(
        "released" => false, "released_by" => nil, "released_at" => nil, "chosen_count" => 1
      )
      expect(ThemeRelease.where(theme_key: "aero")).to be_empty
      expect(chooser.reload.theme).to eq("aero")
    end

    it "changes nothing when the Theme already has that release, keeping who released it" do
      release("aero", by: "system")

      expect { set_released("aero", true) }.not_to change(ThemeRelease, :count)
      expect(json.fetch("meta")).to eq("changed" => false)
      expect(json.dig("data", "released_by")).to eq("system")

      ThemeRelease.delete_all
      set_released("aero", false)
      expect(response).to have_http_status(:ok)
      expect(json.fetch("meta")).to eq("changed" => false)
    end

    it "refuses to unrelease the club default with 422, changing nothing" do
      release("monthly-issue")

      expect { set_released("monthly-issue", false) }.not_to change(ThemeRelease, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "the club default Theme is always released")
    end

    it "answers releasing the club default with no change" do
      set_released("monthly-issue", true)

      expect(response).to have_http_status(:ok)
      expect(json.fetch("meta")).to eq("changed" => false)
      expect(json.dig("data", "released")).to be(true)
    end

    it "answers 404 for a key that is not in the code list, storing nothing" do
      expect { set_released("vaporwave", true) }.not_to change(ThemeRelease, :count)

      expect(response).to have_http_status(:not_found)
      expect(json).to eq("error" => "not_found")
    end

    it "refuses a missing or non-boolean released with 422" do
      [ nil, "yes", 1 ].each do |value|
        set_released("aero", value)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to eq("error" => "released must be true or false")
      end
      expect(ThemeRelease.count).to eq(0)
    end

    it "answers 404 for an unknown key even without data" do
      patch "/api/v1/theme_releases/vaporwave", params: {}, headers: auth_headers_for(admin), as: :json

      expect(response).to have_http_status(:not_found)
      expect(json).to eq("error" => "not_found")
    end

    it "answers 400 without data" do
      patch "/api/v1/theme_releases/aero", params: {}, headers: auth_headers_for(admin), as: :json

      expect(response).to have_http_status(:bad_request)
    end

    it "creates no Pending Change and no bot job" do
      expect { set_released("aero", true) }
        .to not_change(BotJob, :count).and not_change(PendingChange, :count)
    end

    it "is for Admins and Superadmins; Moderators, members and the service token get 403" do
      moderator = create(:user, role_moderator: true)

      [ auth_headers_for(moderator), auth_headers_for(member), service_headers ].each do |headers|
        set_released("aero", true, headers: headers)
        expect(response).to have_http_status(:forbidden)
      end
      expect(ThemeRelease.count).to eq(0)
    end

    it "needs a sign-in" do
      patch "/api/v1/theme_releases/aero", params: { data: { released: true } }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "reaches a Member's session on their next request" do
      set_feature_flag("themes", "live")
      member.update_columns(theme: "aero")

      get "/api/v1/session", headers: auth_headers_for(member)
      expect(json["theme"]).to eq("monthly-issue")

      set_released("aero", true)
      get "/api/v1/session", headers: auth_headers_for(member)
      expect(json["theme"]).to eq("aero")

      set_released("aero", false)
      get "/api/v1/session", headers: auth_headers_for(member)
      expect(json["theme"]).to eq("monthly-issue")
      expect(member.reload.theme).to eq("aero")
    end
  end
end
