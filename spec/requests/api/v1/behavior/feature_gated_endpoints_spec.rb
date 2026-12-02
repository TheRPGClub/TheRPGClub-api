# frozen_string_literal: true

require "rails_helper"

# Every endpoint that belongs to a Feature is behind the feature gate (spec
# #347, ticket #349): a member-token request for a Feature the member cannot
# use gets 404. Each Feature is exercised through one of its real endpoints,
# and every routed controller is checked to declare the Feature it belongs to,
# or to belong to none.
RSpec.describe "feature-gated endpoints", type: :request do
  # One real endpoint per Feature, readable by a plain member when Live.
  endpoints = {
    "game_index" => ->(_user) { "/api/v1/games" },
    "voting_gotm" => ->(_user) { "/api/v1/gotm_rounds" },
    "backlog" => ->(user) { "/api/v1/users/#{user.user_id}/backlog" },
    "collection" => ->(user) { "/api/v1/users/#{user.user_id}/collections" },
    "now_playing" => ->(user) { "/api/v1/users/#{user.user_id}/now_playing" },
    "game_completions" => ->(user) { "/api/v1/users/#{user.user_id}/completions" },
    "reviews" => ->(user) { "/api/v1/users/#{user.user_id}/reviews" },
    "achievement_hub" => ->(_user) { "/api/v1/achievements/feed" },
    "giveaways" => ->(user) { "/api/v1/users/#{user.user_id}/giveaway_settings" },
    "journals" => ->(user) { "/api/v1/users/#{user.user_id}/journal" },
    "feedback" => ->(_user) { "/api/v1/feedback" },
    "news_hub" => ->(_user) { "/api/v1/news_items" },
    "challenges" => ->(_user) { "/api/v1/challenges" },
    "release_calendar" => ->(_user) { "/api/v1/upcoming_releases" },
    "club_codex" => ->(_user) { "/api/v1/codex/fun_facts" },
    "game_lists" => ->(_user) { "/api/v1/game_lists" },
    "franchise_progress" => ->(_user) { "/api/v1/franchises/#{FactoryBot.create(:franchise).franchise_id}/progress/members" },
    "goty_vote" => ->(_user) { "/api/v1/goty_votes" },
    "patch_notes" => ->(_user) { "/api/v1/patches" },
    "roadmap" => ->(_user) { "/api/v1/roadmap" },
    "library_progress" => ->(_user) { "/api/v1/platforms/#{FactoryBot.create(:platform).platform_id}/progress/members" }
  }

  # Features with no endpoint of their own to gate. Themes decides which
  # Themes a Member may choose (Themes::Choice); PUT /me/theme stays open so
  # anyone can return to the default.
  ungated = %w[themes]

  it "covers every registered Feature" do
    expect(endpoints.keys + ungated).to match_array(Features.keys)
  end

  endpoints.each do |key, path_for|
    describe "#{key} (#{Features.fetch(key).name})" do
      let(:member) { create(:user, role_member: true) }
      let(:admin) { create(:user, role_admin: true) }

      it "answers a member when Live" do
        get path_for.call(member), headers: auth_headers_for(member)

        expect(response).to have_http_status(:ok)
      end

      it "is not found for a member in Preview and Off" do
        %w[preview off].each do |state|
          set_feature_flag(key, state)
          get path_for.call(member), headers: auth_headers_for(member)

          expect(response).to have_http_status(:not_found), "member got #{response.status} in #{state}"
        end
      end

      it "answers staff in Preview, as Admin and as Superadmin" do
        set_feature_flag(key, "preview")

        get path_for.call(admin), headers: auth_headers_for(admin)
        expect(response).to have_http_status(:ok)

        get path_for.call(member), headers: auth_headers_for(member, is_dev: true)
        expect(response).to have_http_status(:ok)
      end

      it "is not found for staff when Off" do
        set_feature_flag(key, "off")

        get path_for.call(admin), headers: auth_headers_for(admin)

        expect(response).to have_http_status(:not_found)
      end

      it "answers the bot's service token when Off" do
        set_feature_flag(key, "off")

        get path_for.call(member), headers: service_headers

        expect(response).to have_http_status(:ok)
      end
    end
  end

  # Other Features add games while Game Index is not Live (donating a key,
  # nominating, adding to a collection, importing): the game picker's search
  # and the IGDB import stay open. Browsing the Game Index does not.
  describe "Game Index endpoints other Features depend on" do
    let(:member) { create(:user, role_member: true) }
    let(:game) { create(:game, igdb_id: 900_000 + SecureRandom.random_number(90_000)) }

    before { set_feature_flag("game_index", "off") }

    it "answers the game picker's search and the import of a game already in GameDB" do
      get "/api/v1/games", params: { q: game.title }, headers: auth_headers_for(member)
      expect(response).to have_http_status(:ok)
      expect(json.fetch("data").map { |row| row.fetch("game_id") }).to include(game.game_id)

      post "/api/v1/games", params: { igdb_id: game.igdb_id }, headers: auth_headers_for(member), as: :json
      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "game_id")).to eq(game.game_id)
    end

    it "keeps browsing gated" do
      get "/api/v1/games", headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)

      get "/api/v1/games/#{game.game_id}", headers: auth_headers_for(member)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "the logged-out landing page's winners" do
    it "follows Voting & GOTM's flag" do
      get "/api/v1/public/winners"
      expect(response).to have_http_status(:ok)

      set_feature_flag("voting_gotm", "preview")
      get "/api/v1/public/winners"
      expect(response).to have_http_status(:not_found)
    end
  end

  # Endpoints that embed another Feature's data, each section by the Feature
  # it belongs to (paths under `data`, dot-separated). A member who cannot
  # use that Feature gets the endpoint without the section, never a 404 for
  # the whole page. An endpoint that embeds another Feature's data belongs in
  # this list and leaves the section out with FeatureGate#can_use_feature?.
  embedded = {
    "GET /api/v1/users/:id" => {
      path: ->(user, _game) { "/api/v1/users/#{user.user_id}" },
      sections: {
        "now_playing" => %w[now_playing counts.now_playing],
        "reviews" => %w[reviews counts.reviews],
        "game_completions" => %w[completions counts.completions],
        "backlog" => %w[counts.backlog],
        "collection" => %w[counts.collections],
        "journals" => %w[journal counts.journal]
      }
    },
    "GET /api/v1/games/:id" => {
      path: ->(_user, game) { "/api/v1/games/#{game.game_id}" },
      sections: { "now_playing" => %w[now_playing], "game_completions" => %w[completions] }
    },
    "GET /api/v1/games/:id/profile" => {
      path: ->(_user, game) { "/api/v1/games/#{game.game_id}/profile" },
      sections: {
        "now_playing" => %w[now_playing],
        "game_completions" => %w[completions],
        "collection" => %w[collection_owners],
        "voting_gotm" => %w[associations]
      }
    },
    "GET /api/v1/dashboard" => {
      path: ->(_user, _game) { "/api/v1/dashboard" },
      sections: { "voting_gotm" => %w[gotm nr_gotm] }
    }
  }

  embedded.each do |endpoint, spec|
    describe "#{endpoint}'s embedded Feature sections" do
      let(:member) { create(:user, role_member: true) }
      let(:game) { create(:game) }

      def present_at?(body, dotted)
        *parents, last = dotted.split(".")
        parent = parents.empty? ? body.fetch("data") : body.fetch("data").dig(*parents)
        parent.is_a?(Hash) && parent.key?(last)
      end

      it "has every section while its Feature is Live" do
        get spec[:path].call(member, game), headers: auth_headers_for(member)

        expect(response).to have_http_status(:ok)
        spec[:sections].values.flatten.each do |section|
          expect(present_at?(json, section)).to be(true), "#{section} missing"
        end
      end

      spec[:sections].each do |key, sections|
        it "leaves out #{sections.join(', ')} for a member who cannot use #{Features.fetch(key).name}" do
          set_feature_flag(key, "preview")

          get spec[:path].call(member, game), headers: auth_headers_for(member)

          expect(response).to have_http_status(:ok)
          sections.each { |section| expect(present_at?(json, section)).to be(false), "#{section} still there" }
          others = spec[:sections].except(key).values.flatten
          others.each { |section| expect(present_at?(json, section)).to be(true), "#{section} missing" }
        end
      end
    end
  end

  describe "an endpoint that belongs to no Feature" do
    it "answers whatever the Feature Flags say" do
      user = create(:user, role_member: true)
      set_all_feature_flags("off")

      get "/api/v1/session", headers: auth_headers_for(user)
      expect(response).to have_http_status(:ok)

      get "/api/v1/users/#{user.user_id}", headers: auth_headers_for(user)
      expect(response).to have_http_status(:ok)

      get "/api/v1/dashboard", headers: auth_headers_for(user)
      expect(response).to have_http_status(:ok)
      expect(json.fetch("data")).to eq({})
    end
  end

  # Which Feature each routed controller's endpoints belong to; nil for the
  # endpoints that are not part of any Feature (spec #347: the dashboard,
  # members and profiles, sign-in, the staff desk, bot utilities) and for the
  # shared lookups other Features' pickers depend on.
  declared = {
    # Game Index (games#create and the `q` title search stay open: see
    # "Game Index endpoints other Features depend on" above)
    "api/v1/games" => "game_index",
    "api/v1/game_images" => "game_index",
    "api/v1/game_alternates" => "game_index",
    "api/v1/game_hltb" => "game_index",
    "api/v1/releases" => "game_index",
    # Voting & GOTM
    "api/v1/gotm_rounds" => "voting_gotm",
    "api/v1/gotm_entries" => "voting_gotm",
    "api/v1/nr_gotm_entries" => "voting_gotm",
    "api/v1/nominations" => "voting_gotm",
    "api/v1/votes" => "voting_gotm",
    "api/v1/voting_rounds" => "voting_gotm",
    "api/v1/voting_events" => "voting_gotm",
    "api/v1/voting_info" => "voting_gotm",
    "api/v1/public/winners" => "voting_gotm",
    # Backlog
    "api/v1/backlog" => "backlog",
    # Collection
    "api/v1/collections" => "collection",
    "api/v1/collection_csv_imports" => "collection",
    "api/v1/collection_csv_import_items" => "collection",
    "api/v1/steam_collection_imports" => "collection",
    "api/v1/steam_collection_import_items" => "collection",
    "api/v1/steam_app_gamedb_maps" => "collection",
    # Now Playing
    "api/v1/now_playing" => "now_playing",
    # Game Completions
    "api/v1/completions" => "game_completions",
    "api/v1/completionator_imports" => "game_completions",
    "api/v1/completionator_import_items" => "game_completions",
    # Reviews
    "api/v1/reviews" => "reviews",
    "api/v1/review_revisions" => "reviews",
    # Achievement Hub
    "api/v1/achievements" => "achievement_hub",
    "api/v1/achievement_sets" => "achievement_hub",
    "api/v1/member_achievements" => "achievement_hub",
    "api/v1/linked_accounts" => "achievement_hub",
    "api/v1/achievement_highlights" => "achievement_hub",
    # Giveaways
    "api/v1/game_keys" => "giveaways",
    "api/v1/giveaway_settings" => "giveaways",
    # Journals
    "api/v1/journal" => "journals",
    "api/v1/journal_message_contexts" => "journals",
    # Feedback
    "api/v1/feedback" => "feedback",
    "api/v1/feedback_screenshots" => "feedback",
    # News Hub
    "api/v1/news_items" => "news_hub",
    "api/v1/challenges" => "challenges",
    "api/v1/challenge_runs" => "challenges",
    "api/v1/challenge_pool_proposals" => "challenges",
    "api/v1/challenge_editions" => "challenges",
    "api/v1/challenge_settings" => "challenges",
    "api/v1/challenge_activity" => "challenges",
    "api/v1/news_categories" => "news_hub",
    "api/v1/news_import" => "news_hub",
    "api/v1/news_category_preferences" => "news_hub",
    "api/v1/news_marks" => "news_hub",
    # Release Calendar
    "api/v1/upcoming_releases" => "release_calendar",
    "api/v1/hidden_platforms" => "release_calendar",
    # Club Codex
    "api/v1/codex/fun_facts" => "club_codex",
    "api/v1/codex/history_events" => "club_codex",
    "api/v1/codex/lore_entries" => "club_codex",
    "api/v1/codex/entry_images" => "club_codex",
    "api/v1/codex/entries" => "club_codex",
    "api/v1/codex/entry_links" => "club_codex",
    "api/v1/game_lists" => "game_lists",
    # Patch Notes
    "api/v1/patches" => "patch_notes",
    "api/v1/patch_marks" => "patch_notes",
    # Not part of any Feature.
    "api/v1/health" => nil,
    "api/v1/sessions" => nil,
    "api/v1/dashboards" => nil,
    "api/v1/users" => nil,
    "api/v1/feature_access" => nil,
    "api/v1/features" => nil,
    "api/v1/theme_releases" => nil,
    "api/v1/feature_preferences" => nil,
    "api/v1/pinned_pages" => nil,
    # The Member's Theme: the Themes Feature limits which Themes they may
    # choose, never returning to the default (ticket api#524).
    "api/v1/member_themes" => nil,
    # Dashboard Panels are part of how the site works, not a Feature (spec
    # api#421); each panel needs its own Feature, checked per panel.
    "api/v1/dashboard_panels" => nil,
    # The Birth Date is the member's, not the Challenges Feature's: Birthdays
    # and the Birthday Post use it too (ticket #380, spec #396).
    "api/v1/birth_dates" => nil,
    # Birthdays are a utility, not a Feature (spec #396, api#400).
    "api/v1/birthdays" => nil,
    "api/v1/user_roles" => nil,
    "api/v1/user_avatar_history" => nil,
    "api/v1/user_nick_history" => nil,
    "api/v1/user_socials" => nil,
    "api/v1/social_platforms" => nil,
    "api/v1/favorites" => nil,
    "api/v1/wizard_sessions" => nil,
    "api/v1/presence_prompts" => nil,
    "api/v1/presence_prompt_opts" => nil,
    "api/v1/igdb" => nil,
    "api/v1/platforms" => nil,
    "api/v1/regions" => nil,
    "api/v1/genres" => nil,
    "api/v1/themes" => nil,
    "api/v1/perspectives" => nil,
    "api/v1/modes" => nil,
    "api/v1/franchises" => nil,
    "api/v1/franchise_changes" => nil,
    "api/v1/franchise_suggestions" => nil,
    "api/v1/companies" => nil,
    # Platform and Company Libraries (spec api#539): part of GameDB, ungated.
    "api/v1/libraries" => nil,
    "api/v1/library_progress" => "library_progress",
    "api/v1/library_progress_members" => "library_progress",
    "api/v1/engines" => nil,
    "api/v1/threads" => nil,
    "api/v1/thread_game_links" => nil,
    "api/v1/release_announcements" => nil,
    "api/v1/rss_feeds" => nil,
    "api/v1/rss_feed_items" => nil,
    "api/v1/public_reminders" => nil,
    "api/v1/starboard" => nil,
    "api/v1/bot_jobs" => nil,
    "api/v1/bot_presence" => nil,
    "api/v1/bot_say" => nil,
    "api/v1/memberscan" => nil,
    "api/v1/guild_channels" => nil,
    "api/v1/image_backfill_runs" => nil,
    "api/v1/live_events" => nil,
    "api/v1/search_synonyms" => nil,
    "api/v1/search_synonym_groups" => nil,
    "api/v1/search_synonym_drafts" => nil,
    "api/v1/playtime" => nil,
    # Intake and the versions read stay open while Patch Notes is Off (api#514).
    "api/v1/pending_changes" => "patch_notes",
    "api/v1/manual_playtimes" => nil,
    "api/v1/playthroughs" => nil,
    "api/v1/franchise_progress" => "franchise_progress",
    "api/v1/goty_votes" => "goty_vote",
    "api/v1/goty_nominations" => "goty_vote",
    "api/v1/goty_ballot_votes" => "goty_vote",
    # Roadmap (spec api#505)
    "api/v1/roadmap" => "roadmap",
    "api/v1/roadmap_milestones" => "roadmap",
    "api/v1/roadmap_items" => "roadmap",
    # The About page's service status (spec api#535): public, no Feature.
    "api/v1/service_status" => nil
  }

  it "has every routed controller declare the Feature it belongs to, or none" do
    routed = Rails.application.routes.routes.filter_map { |route| route.defaults[:controller] }
      .grep(%r{\Aapi/v1/}).uniq

    expect(routed).to match_array(declared.keys)
    routed.each do |controller|
      klass = "#{controller.camelize}Controller".constantize
      expect(klass.feature_key).to eq(declared.fetch(controller)), "#{controller} declares #{klass.feature_key.inspect}"
    end
  end
end
