Rails.application.routes.draw do
  mount Rswag::Ui::Engine => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"
  root "api/v1/health#show"
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :auth do
    get "discord", to: "discord#start"
    get "discord/callback", to: "discord#callback"
    delete "logout", to: "sessions#destroy"
  end

  namespace :api do
    namespace :v1 do
      get "health", to: "health#show"
      get "session", to: "sessions#show"
      # The signed-in Member's Theme (spec api#523, ticket api#524).
      put "me/theme", to: "member_themes#update"
      get "dashboard", to: "dashboards#show"
      # Feature Flags (spec #347): Admins and Superadmins list every Feature
      # and change its state; the bot names the acting Discord user.
      get   "features",      to: "features#index"
      patch "features/:key", to: "features#update"
      get   "theme_releases",      to: "theme_releases#index"
      patch "theme_releases/:key", to: "theme_releases#update"

      # Unauthenticated, read-only club content for www's logged-out landing.
      namespace :public do
        get "winners", to: "winners#index"
      end

      # IGDB discovery proxy (#122); declared before `resources :games` for
      # locality with the create-from-IGDB endpoint it feeds.
      get "igdb/search", to: "igdb#search"

      resources :games, only: %i[index show create update] do
        resources :images, only: %i[index create update destroy], controller: "game_images"

        # GOTY Vote (ticket api#478): Game of the Year eligibility for many
        # games at once (?year=&game_ids=1,2,3), before the `:id` routes.
        collection do
          get "goty_eligibility", to: "goty_votes#eligibilities"
        end

        member do
          post "refresh-images", to: "games#refresh_images"
          post "refresh-releases", to: "games#refresh_releases"
          post "alternates", to: "game_alternates#create"
          delete "alternates/:alt_game_id", to: "game_alternates#destroy"
          get "relations", to: "games#relations"
          post "hltb", to: "games#upsert_hltb"
          post "hltb/lookup", to: "game_hltb#lookup"
          get "profile", to: "games#profile"
          get "releases", to: "games#releases"
          post "releases", to: "releases#create"
          get "now_playing", to: "now_playing#game_index"
          get "completions", to: "completions#game_index"
          get "collections", to: "collections#game_index"
          get "reviews", to: "reviews#game_index"
          get "journal", to: "journal#game_index"
          get "release_announcements", to: "release_announcements#game_index"
          # The bulk-sync lives on the bare path: swagger, the rswag spec, and
          # the bot's GameReleaseAnnouncement.syncReleaseAnnouncements all PATCH
          # /games/:id/release_announcements — the original "/sync" spelling
          # (#109) existed only here in routes.rb and 404ed every bot sweep.
          patch "release_announcements", to: "release_announcements#sync"
          put "release_announcements", to: "release_announcements#sync"
          get "threads", to: "threads#game_index"
          # Achievement Hub game showcase (api-09).
          get "achievement_sets", to: "achievements#game_sets"
          # Game Lists (ticket api#446): the lists holding the game.
          get "game_lists", to: "game_lists#game_index"
          # GOTY Vote (ticket api#472): Game of the Year eligibility for ?year=.
          get "goty_eligibility", to: "goty_votes#eligibility"
          # Franchise suggestions (ticket api#489) for Game Edit's role lanes.
          get "franchise_suggestions", to: "franchise_suggestions#index"
        end
      end

      # Achievement Hub: the community feed (api-09), the set page (api-09)
      # and the admin-only manual fix for a set's GameDB link (api-08).
      get "achievements/feed", to: "achievements#feed"
      resources :achievement_sets, only: %i[show update] do
        get "search", on: :collection, to: "achievement_sets#search"
      end

      # Each Platform's and Company's Library (spec api#539).
      resources :platforms, only: %i[index show create] do
        # The /platforms index (ticket api#544): tiles with counts, covers
        # and the viewer's Library Progress.
        get "browse", on: :collection, to: "libraries#browse", defaults: { library: "platform" }
        get "library", on: :member, to: "libraries#show", defaults: { library: "platform" }
        # Library Progress (spec api#539), behind the `library_progress`
        # Feature: a member's meters (ticket api#542) and the community side
        # (ticket api#543).
        get "progress", on: :member, to: "library_progress#show", defaults: { library: "platform" }
        get "progress/members", on: :member, to: "library_progress_members#show", defaults: { library: "platform" }
      end
      resources :regions, only: %i[index show create]
      resources :genres, only: %i[index show create]
      resources :themes, only: %i[index show create]
      resources :perspectives, only: %i[index show create]
      resources :modes, only: %i[index show create]
      # Franchise editing (spec api#442): Regulars and above link and unlink
      # games, set Mainline and undo changes; Admins and above rename, merge
      # and delete.
      resources :franchises, only: %i[index show create update destroy] do
        # The /franchises index (spec api#487): tiles with counts, covers
        # and the viewer's Mainline progress.
        get "browse", on: :collection
        member do
          put "games/:game_id", action: :link_game, as: :link_game
          delete "games/:game_id", action: :unlink_game, as: :unlink_game
          post "merge"
          get "changes", to: "franchise_changes#index"
          # Franchise Progress (spec api#457): a member's meters and the
          # members table, behind the `franchise_progress` Feature.
          get "progress", to: "franchise_progress#show"
          get "progress/members", to: "franchise_progress#members"
        end
      end
      post "franchise_changes/:id/undo", to: "franchise_changes#undo", as: :undo_franchise_change
      resources :companies, only: %i[index show] do
        # The /companies index (ticket api#544).
        get "browse", on: :collection, to: "libraries#browse", defaults: { library: "company" }
        get "library", on: :member, to: "libraries#show", defaults: { library: "company" }
        # Library Progress (spec api#539), behind the `library_progress`
        # Feature: a member's meters (ticket api#542) and the community side
        # (ticket api#543).
        get "progress", on: :member, to: "library_progress#show", defaults: { library: "company" }
        get "progress/members", on: :member, to: "library_progress_members#show", defaults: { library: "company" }
      end
      resources :engines, only: %i[index show create]

      resources :users, param: :user_id, only: %i[index show update] do
        # Discord member-sync collection writes (#105): upsert-by-discord_id and
        # the `memberscan` bulk departure reconciliation. Both are POSTs, so they
        # never collide with the GET `:user_id` show route.
        collection do
          post "upsert"
          post "mark_departed"
          # Cross-member avatar-history leaderboard (#145). A GET on the
          # collection — declared here (before the `:user_id` member routes) so
          # `avatar_history_counts` is never captured as a user id by `show`.
          get "avatar_history_counts", to: "user_avatar_history#counts"
        end
        member do
          # Service-only: the bot reports the member's current Discord role
          # IDs on a guild member update; the API derives the role flags.
          put "roles", to: "user_roles#update"
          # Service-only: what this Discord user may use, for the bot's
          # feature gate (spec #347).
          get "feature_access", to: "feature_access#show"
          get "avatar"
          get "profile-image"
          get "avatar_history", to: "user_avatar_history#index"
          post "avatar_history", to: "user_avatar_history#create"
          get "nick_history", to: "user_nick_history#index"
          get "collections/platform_summary", to: "collections#platform_summary"
          get "collections", to: "collections#index"
          post "collections", to: "collections#create"
          # Declared before `completions` so the path reads clearly; `common`
          # and `months` are fixed segments, never a completion id.
          get "completions/common", to: "completions#common"
          get "completions/months", to: "completions#months"
          get "completions/export", to: "completions#export"
          get "completions", to: "completions#index"
          post "completions", to: "completions#create"
          get "favorites", to: "favorites#index"
          post "favorites", to: "favorites#create"
          # The author's own Drafts (author and Admins only).
          get "reviews/drafts", to: "reviews#drafts"
          get "reviews", to: "reviews#index"
          post "reviews", to: "reviews#create"
          get "backlog/pick", to: "backlog#pick"
          get "backlog", to: "backlog#index"
          post "backlog", to: "backlog#create"
          get "now_playing", to: "now_playing#user_index"
          post "now_playing", to: "now_playing#create"
          get "socials", to: "user_socials#index"
          post "socials", to: "user_socials#create"
          get "journal/status", to: "journal#status"
          get "journal", to: "journal#index"
          post "journal", to: "journal#create"
          get "presence_prompts", to: "presence_prompts#index"
          post "presence_prompts", to: "presence_prompts#create"
          get "presence_prompt_opts", to: "presence_prompt_opts#show"
          put "presence_prompt_opts", to: "presence_prompt_opts#update"
          get "giveaway_settings", to: "giveaway_settings#show"
          patch "giveaway_settings", to: "giveaway_settings#update"
          get "feature_preferences", to: "feature_preferences#show"
          patch "feature_preferences", to: "feature_preferences#update"
          # Pinned Pages (tickets api#418, api#419): the member's own sidebar pins.
          get "pinned_pages", to: "pinned_pages#show"
          put "pinned_pages", to: "pinned_pages#update"
          delete "pinned_pages", to: "pinned_pages#destroy"
          # Dashboard Panels (ticket api#422): the member's own dashboard panels.
          get "dashboard_panels", to: "dashboard_panels#show"
          put "dashboard_panels", to: "dashboard_panels#update"
          delete "dashboard_panels", to: "dashboard_panels#destroy"
          post "dashboard_panels/seen", to: "dashboard_panels#seen"
          # Hidden Platforms (ticket api#427): the member's own Release Calendar platforms to leave out.
          get "hidden_platforms", to: "hidden_platforms#show"
          put "hidden_platforms", to: "hidden_platforms#update"
          # Challenges (ticket #380): the member's Birth Date.
          get "birth_date", to: "birth_dates#show"
          put "birth_date", to: "birth_dates#update"
          # Challenges (ticket #379): the member's Challenge DM opt-out.
          get "challenge_settings", to: "challenge_settings#show"
          patch "challenge_settings", to: "challenge_settings#update"
          # Challenges (ticket #378): the member's Runs, for their profile.
          get "challenge_runs", to: "challenge_runs#user_index"
          # Game Lists (ticket api#446): the member's lists, for their profile.
          get "game_lists", to: "game_lists#user_index"
          # Playtime (spec api#457, ticket api#458): one member's Playtime for a
          # game, their Manual Playtime, and settling a mismatch.
          get "games/:game_id/playtime", to: "playtime#show"
          post "games/:game_id/playtime/mismatches", to: "playtime#settle_mismatch"
          post "games/:game_id/manual_playtimes", to: "manual_playtimes#create"
          # Playthroughs (ticket api#459): start one.
          post "games/:game_id/playthroughs", to: "playthroughs#create"
          get "news_category_preferences", to: "news_category_preferences#show"
          patch "news_category_preferences", to: "news_category_preferences#update"
          # The News Mark (spec api#494, ticket api#495): how far the member has seen the News Hub.
          get "news_mark", to: "news_marks#show"
          put "news_mark", to: "news_marks#update"
          # The Patch Mark (spec api#510, ticket api#512): the newest Patch the member has seen.
          get "patch_mark", to: "patch_marks#show"
          put "patch_mark", to: "patch_marks#update"
          get "game_keys", to: "game_keys#user_index"
          get "claimed_game_keys", to: "game_keys#claimed_index"
          get "wizard_sessions", to: "wizard_sessions#user_index"
          post "wizard_sessions", to: "wizard_sessions#upsert"
          delete "wizard_sessions", to: "wizard_sessions#destroy_historical"
          post "collection_csv_imports", to: "collection_csv_imports#create"
          get "collection_csv_imports/active", to: "collection_csv_imports#active"
          post "completionator_imports", to: "completionator_imports#create"
          get "completionator_imports/active", to: "completionator_imports#active"
          post "steam_collection_imports", to: "steam_collection_imports#create"
          get "steam_collection_imports/active", to: "steam_collection_imports#active"
          get "steam_app_gamedb_maps/historical", to: "steam_app_gamedb_maps#historical"
          # Achievement Hub reads (api-09).
          get "achievements/summary", to: "member_achievements#summary"
          get "achievements/sets", to: "member_achievements#sets"
          get "achievements/unlocks", to: "member_achievements#unlocks"
          # Linked Accounts (api-05). Owner-only; an admin may also unlink.
          get "linked_accounts", to: "linked_accounts#index"
          post "linked_accounts", to: "linked_accounts#create"
          delete "linked_accounts/:id", to: "linked_accounts#destroy"
          post "linked_accounts/:id/retry", to: "linked_accounts#retry"
          post "linked_accounts/:id/sync", to: "linked_accounts#sync"
        end
      end

      resources :wizard_sessions, only: %i[update destroy]
      # Collection CSV import jobs (#163). The user-scoped create/active reads
      # live under `users` above; `summary` and the nested `items/next_pending`
      # poll are declared as member routes here so they aren't captured by the
      # `:id` show route.
      resources :collection_csv_imports, only: %i[show update] do
        member do
          get "summary"
          get "items/next_pending", to: "collection_csv_import_items#next_pending"
          # Server-side import workflow (#290).
          post "advance"
        end
      end
      resources :collection_csv_import_items, only: %i[show update] do
        member do
          post "apply", action: :apply_selection
          post "skip"
          post "remap"
          get "igdb_candidates"
        end
      end
      # Completionator import jobs (#164), same shape as collection_csv_imports
      # above. The user-scoped create/active reads live under `users`;
      # `summary` and the nested `items/next_pending` poll are member routes
      # so they aren't captured by the `:id` show route.
      # `advance` and the item workflow routes (#291) drive the server-side
      # review loop for the web.
      resources :completionator_imports, only: %i[show update] do
        member do
          get "summary"
          post "advance"
          get "items/next_pending", to: "completionator_import_items#next_pending"
        end
      end
      resources :completionator_import_items, only: %i[show update] do
        member do
          post "match"
          post "add_completion"
          post "update_completion"
          post "skip"
          get "igdb_candidates"
        end
      end
      # Steam collection import jobs (#166), same shape as
      # collection_csv_imports above, except `create` is not user-nested (the
      # owner user_id is given in the body) and items are bulk-inserted via a
      # separate member route rather than as part of `create`. `active` lives
      # under `users` above; `items/next_pending` and `items/counts` are
      # member routes so they aren't captured by the `:id` show route.
      resources :steam_collection_imports, only: %i[create show update] do
        member do
          post "items", to: "steam_collection_import_items#create"
          get "items/next_pending", to: "steam_collection_import_items#next_pending"
          get "items/counts", to: "steam_collection_import_items#counts"
          post "advance"
        end
      end
      # Server-side workflow actions on one item (#289): apply a GameDB or
      # IGDB game, skip, re-search under another title, IGDB suggestions.
      resources :steam_collection_import_items, only: %i[show update] do
        member do
          post "apply", action: :apply_selection
          post "skip"
          post "remap"
          get "igdb_candidates"
        end
      end
      # Steam app -> GameDB game mapping cache (#166), shared across every
      # user's import. `create` upserts keyed on steam_app_id; `show` is
      # keyed on steam_app_id too (not the internal map_id), so it's declared
      # manually rather than via `resources`.
      get "steam_app_gamedb_maps/:steam_app_id", to: "steam_app_gamedb_maps#show"
      post "steam_app_gamedb_maps", to: "steam_app_gamedb_maps#create"
      resources :collections, only: %i[show update destroy]
      resources :completions, only: %i[show update destroy] do
        collection do
          get "leaderboard"
          # The club-wide feed behind the `completions_club` Dashboard Panel.
          get "recent"
        end
      end
      resources :manual_playtimes, only: %i[update destroy]
      resources :playthroughs, only: :update do
        member { post :abandon }
      end
      resources :favorites, only: %i[show update destroy]
      # The club-wide feed behind the `reviews` Dashboard Panel.
      get "reviews", to: "reviews#recent"
      resources :reviews, only: %i[show update destroy] do
        member { post :publish }
        # Revisions of a Review (spec api#430): its history, and Revisit.
        resources :revisions, only: %i[index create], controller: "review_revisions"
      end
      resources :review_revisions, only: %i[update destroy] do
        member { post :publish }
      end
      resources :backlog, only: %i[show update destroy]
      # Cross-member now-playing (bot parity, #104). `index` is the all-members
      # list with `game_ids[]` / `q` filters, open to any signed-in member (the
      # club Now Playing Dashboard Panel, api#423); `:id` is the entry_id
      # for the single-entry read, note/platform/sort update and delete. The
      # per-user list + create live under the `users` member block above.
      resources :now_playing, only: %i[index show update destroy]
      resources :social_platforms, only: %i[index create]
      resources :user_socials, only: %i[show update destroy]
      # Journal search + contributors (bot parity, #103). Declared before the
      # `resources` block so the fixed `contributors` sub-path and the bare
      # `journal_entries` search index are never captured by the `:id` show
      # route. `search` is the cross-user/global entry search (`q`, `game_id`,
      # `user_id` filters); `contributors` lists users with at least one entry.
      get "journal_entries/contributors", to: "journal#contributors"
      get "journal_entries",              to: "journal#search"
      resources :journal_entries, only: %i[show update destroy], controller: "journal"
      # markResolved (#110): service-only resolution of a presence prompt by its
      # Discord interaction/message id. Creation + listing live under /users.
      resources :presence_prompts, only: %i[update]
      resources :game_keys, only: %i[index create show destroy] do
        member do
          post "claim", to: "game_keys#claim"
        end
      end
      # Service-only "due" poll feed (#109). Declared before the resource so the
      # fixed `due` sub-path is never captured by the `:id` show route.
      get "release_announcements/due", to: "release_announcements#due"
      # Manual Release edit/delete (api#439); create is POST /games/:id/releases.
      resources :releases, only: %i[update destroy]
      resources :release_announcements, only: %i[show create update destroy] do
        member { post "skip" }
      end
      resources :threads, only: %i[index show create update] do
        member do
          post "links", to: "thread_game_links#create"
          delete "links", to: "thread_game_links#destroy_all"
          delete "links/:game_id", to: "thread_game_links#destroy"
        end
      end
      # GOTM / NR-GOTM history grouped and paged by round, and one closed
      # round in full for the Round Page (read-only).
      resources :gotm_rounds, only: %i[index show], param: :round, constraints: { round: /\d+/ } do
        collection { get "current" }
      end
      # `POST .../rounds` adds a whole round in one transaction (#331).
      resources :gotm_entries, only: %i[index show create update destroy] do
        collection { post "rounds", action: :create_round }
      end
      resources :nr_gotm_entries, only: %i[index show create update destroy] do
        collection { post "rounds", action: :create_round }
      end
      # GOTM / NR-GOTM nominations: the round list (open read) plus single-user
      # read, upsert and round-scoped deletes for the bot's `/nominate`
      # migration (bot parity, #97). These hang off the round, not a nomination
      # id, so they live here rather than under a `resources` block. The
      # collection POST/DELETE share a path with the GET list — only the verb
      # differs.
      get    "gotm_entries/:round/nominations",          to: "nominations#gotm",        as: :gotm_entry_nominations
      get    "gotm_entries/:round/nominations/:user_id", to: "nominations#show_gotm",   as: :gotm_entry_nomination
      post   "gotm_entries/:round/nominations",          to: "nominations#create_gotm"
      delete "gotm_entries/:round/nominations/:user_id", to: "nominations#destroy_gotm"
      delete "gotm_entries/:round/nominations",          to: "nominations#destroy_all_gotm"
      get    "nr_gotm_entries/:round/nominations",          to: "nominations#nr_gotm",          as: :nr_gotm_entry_nominations
      get    "nr_gotm_entries/:round/nominations/:user_id", to: "nominations#show_nr_gotm",     as: :nr_gotm_entry_nomination
      post   "nr_gotm_entries/:round/nominations",          to: "nominations#create_nr_gotm"
      delete "nr_gotm_entries/:round/nominations/:user_id", to: "nominations#destroy_nr_gotm"
      delete "nr_gotm_entries/:round/nominations",          to: "nominations#destroy_all_nr_gotm"
      # GOTM / NR-GOTM nomination votes (#173): cast/toggle (owner or service), the
      # anonymous tally, the identified round list, a single voter's votes and
      # the round-scoped reset. Same round-scoped shape as the nominations
      # above. `tally` is a fixed sub-path, declared before the `:user_id`
      # catch-all so it is never captured as a voter id.
      get    "gotm_entries/:round/votes/tally",    to: "votes#gotm_tally",   as: :gotm_entry_vote_tally
      get    "gotm_entries/:round/votes",          to: "votes#gotm",         as: :gotm_entry_votes
      get    "gotm_entries/:round/votes/:user_id", to: "votes#show_gotm",    as: :gotm_entry_user_votes
      post   "gotm_entries/:round/votes",          to: "votes#create_gotm"
      delete "gotm_entries/:round/votes",          to: "votes#destroy_all_gotm"
      get    "nr_gotm_entries/:round/votes/tally",    to: "votes#nr_gotm_tally",   as: :nr_gotm_entry_vote_tally
      get    "nr_gotm_entries/:round/votes",          to: "votes#nr_gotm",         as: :nr_gotm_entry_votes
      get    "nr_gotm_entries/:round/votes/:user_id", to: "votes#show_nr_gotm",    as: :nr_gotm_entry_user_votes
      post   "nr_gotm_entries/:round/votes",          to: "votes#create_nr_gotm"
      delete "nr_gotm_entries/:round/votes",          to: "votes#destroy_all_nr_gotm"
      # No destroy: Feedback is kept and reviewed with approve/reject (#319, spec api#498).
      resources :feedback, only: %i[index show create update] do
        # A Bug Report's one screenshot (api#500): add or replace, remove.
        resource :screenshot, only: %i[update destroy], controller: "feedback_screenshots"
        member do
          post :approve
          post :reject
          post :duplicate
          post :kind, action: :change_kind
          post :withdraw
          post :upvote
          delete :upvote, action: :remove_upvote
        end
      end
      resources :rss_feeds, only: %i[index show create update destroy] do
        resources :items, only: %i[index create], controller: "rss_feed_items"
      end
      resources :public_reminders, only: %i[index show create update destroy] do
        collection { get "due" }
      end
      resources :starboard, param: :message_id, only: %i[index show create update destroy]
      # Journal message contexts (bot parity, #84/#165). Keyed on the
      # composite (channel_id, message_id) rather than a single :id, so this
      # is hand-rolled instead of `resources`. The bulk prune route shares the
      # bare collection path with #index/#create (distinguished by verb).
      delete "journal_message_contexts/:channel_id/:message_id", to: "journal_message_contexts#destroy"
      get    "journal_message_contexts", to: "journal_message_contexts#index"
      post   "journal_message_contexts", to: "journal_message_contexts#create"
      delete "journal_message_contexts", to: "journal_message_contexts#prune"
      resources :voting_info, only: %i[index show create update destroy] do
        collection { get "current" }
      end
      # The backend-owned round lifecycle and the bot's outbox of posts it
      # calls for (see VotingRound, VotingEvent).
      resources :voting_rounds, only: %i[index show update] do
        collection do
          get "current"
          post "current/repost_panels", action: :repost_panels
        end
        member do
          post "resolve_tie"
          post "publish_results"
        end
      end
      # The yearly GOTY Vote (spec api#471), keyed by the year it decides.
      resources :goty_votes, param: :year, only: %i[index show update] do
        # The Current GOTY Vote (spec api#481), in the year's shape.
        collection do
          get "current"
        end
        # Game of the Year nominations (api#473).
        resources :nominations, controller: "goty_nominations", only: %i[index create destroy]
        # Award voting (api#474): cast or toggle, and the admin tie pick.
        resources :votes, controller: "goty_ballot_votes", only: %i[create]
        member do
          post "awards/:award/resolve_tie", to: "goty_votes#resolve_tie", as: :resolve_tie
        end
      end
      post "voting_events/claim",   to: "voting_events#claim"
      post "voting_events/:id/ack", to: "voting_events#ack"
      # The bot job queue (web parity 2): the bot polls, claims and acks
      # (service-only); the requesting member and staff read a job's status.
      get  "bot_jobs",             to: "bot_jobs#index"
      post "bot_jobs/claim",       to: "bot_jobs#claim"
      post "bot_jobs/:id/done",    to: "bot_jobs#done"
      post "bot_jobs/:id/failed",  to: "bot_jobs#failed"
      get  "bot_jobs/:id",         to: "bot_jobs#show"
      # The About page's service status (spec api#535): the bot's last check-in,
      # public and read without Postgres.
      get  "service_status",       to: "service_status#show"
      # The image backfill (Superadmin, #338): start a run, read its progress.
      get  "image_backfill_runs/latest", to: "image_backfill_runs#latest"
      resources :image_backfill_runs, only: %i[create show]
      # Live events (Moderator and up; the bot records its thread and event ids, #336).
      resources :live_events, only: %i[index show create]
      patch "live_events/:id", to: "live_events#update"
      # Superadmin bot actions (#337): the bot says a message, or scans the
      # guild's members, as a bot job.
      post "bot_say",    to: "bot_say#create"
      post "memberscan", to: "memberscan#create"
      # The bot's Achievement Hub Highlights and alerts (service-only).
      get  "achievements/highlights/pending", to: "achievement_highlights#pending"
      post "achievements/highlights/ack",     to: "achievement_highlights#ack"
      post "achievements/alerts/ack",         to: "achievement_highlights#ack_alert"
      # Bot presence history (service-only, #94). The Discord bot records each
      # `/setpresence` change and reads back the latest/recent activity as it
      # migrates `BotPresenceHistory` off direct SQL (RPGClub_GameDB#795). Plain
      # routes (no `:id` member): the list and create share a path; `latest` is
      # a fixed sub-path. Every action requires the bot bearer token.
      get  "bot_presence/latest", to: "bot_presence#latest"
      get  "bot_presence",        to: "bot_presence#index"
      post "bot_presence",        to: "bot_presence#create"
      # The guild's Discord channels (web parity 2, #313): open text-channel
      # list for pickers; the bot's full sync and per-channel upsert/delete are
      # service-only. `sync` is declared before the `:channel_id` routes so it
      # is never captured as a channel id.
      get    "guild_channels",             to: "guild_channels#index"
      post   "guild_channels/sync",        to: "guild_channels#sync"
      put    "guild_channels/:channel_id", to: "guild_channels#upsert"
      delete "guild_channels/:channel_id", to: "guild_channels#destroy"
      resources :search_synonyms, only: %i[index show create update destroy]
      resources :search_synonym_groups, only: %i[index show create update destroy] do
        # Bulk-delete a group's terms (#108) — service/admin only. The group is
        # kept; used for the bot's atomic replace-terms flow.
        member { delete "terms", to: "search_synonym_groups#destroy_terms" }
        # Replace all of a group's terms in one transaction (#333), Admin and up.
        member { put "terms", to: "search_synonym_groups#replace_terms" }
      end
      resources :search_synonym_drafts, only: %i[index show create update destroy]
      # The Release Calendar (spec #389): GameDB's Upcoming Releases.
      get "upcoming_releases", to: "upcoming_releases#index"
      # The Roadmap (spec api#505): Milestones and Roadmap Items.
      get "roadmap", to: "roadmap#show"
      # Staff editing (ticket api#507). Each `order` route is drawn before the
      # `:id` routes it would otherwise be read as.
      scope "roadmap" do
        resources :milestones, controller: "roadmap_milestones", only: %i[create update destroy] do
          put :order, on: :collection
          member do
            put    "items/order", action: :order_items
            post   "reach",       action: :reach
            delete "reach",       action: :unreach
          end
        end
        resources :items, controller: "roadmap_items", only: %i[create update destroy] do
          member do
            put    "move", action: :move
            post   "ship", action: :ship
            delete "ship", action: :unship
          end
        end
      end
      # Club Codex (spec #397): its three parts' entries, gated by the
      # `club_codex` Feature.
      namespace :codex do
        resources :fun_facts, only: %i[index show create update destroy] do
          # The Fun Fact queue (ticket #405): the next one, marked shown.
          post :draw, on: :collection
          # Today's Daily Fun Fact, or the latest earlier one (a pure read).
          get :today, on: :collection
        end
        resources :history_events, only: %i[index show create update destroy]
        resources :lore_entries, only: %i[index show create update destroy]
        # Across the three parts: the entry search and an entry's "See also"
        # links (ticket #409), and any entry's images (ticket #410).
        get "entries", to: "entries#index"
        put "entries/:id/links", to: "entry_links#update"
        resources :entries, only: [] do
          resources :images, only: %i[create destroy], controller: "entry_images"
        end
      end
      # Patch Notes (spec api#510, ticket api#511): Patches by number, gated
      # by the `patch_notes` Feature. Anyone reads the published ones;
      # Admins and Superadmins write, publish, unpublish and delete drafts.
      resources :patches, only: %i[index show create update destroy], param: :number do
        member do
          post :publish
          post :unpublish
          # Posting to Discord (ticket api#513): staff queue the post and its
          # edits; the bot records the message it posted or removed.
          post :post, action: :queue_post
          post :update_post, action: :queue_post_update
          put :discord_post, action: :record_post
          delete :discord_post, action: :clear_post
        end
      end
      # Upcoming Birthdays (spec #396, api#400): the shared Birthdays in the
      # next 30 club days.
      get "birthdays/upcoming", to: "birthdays#upcoming"
      # Pending Changes (spec api#510, ticket api#514): the versioning job
      # reports merges with its release token; Admins and Superadmins list,
      # dismiss and undo them, and set which ones a Patch covers. Anyone
      # reads the current versions.
      resources :pending_changes, only: %i[index create] do
        member do
          post :dismiss
          post :undismiss
        end
      end
      put "patches/:number/pending_changes", to: "pending_changes#cover"
      get "versions", to: "pending_changes#versions"
      # News Hub (spec #355): the fixed News Categories; the members' feed of
      # News Items; the bot records (PUT, an upsert) and removes News Items
      # by their Discord message id (service-only), lists those with no
      # News Copy yet (service-only, ticket #368), and changes a News Item's
      # News Category for its author or staff (service-only, ticket #369).
      # The News Feed Stamp is open to anyone: the News page polls it.
      get "news_categories", to: "news_categories#index"
      get    "news_items",                      to: "news_items#index"
      get    "news_items/stamp",                to: "news_items#stamp"
      get    "news_items/shelves",              to: "news_items#shelves"
      get    "news_items/uncopied",             to: "news_items#uncopied"
      put    "news_items/:message_id",          to: "news_items#update"
      put    "news_items/:message_id/category", to: "news_items#change_category"
      delete "news_items/:message_id",          to: "news_items#destroy"
      # The News Import (ticket #359): staff, through the bot, list the
      # unsorted imported News Items, assign their News Categories and read
      # counts.
      get  "news_import/items",       to: "news_import#unsorted"
      post "news_import/assignments", to: "news_import#assign"
      get  "news_import/status",      to: "news_import#status"
      # Challenges (spec #376, ticket #377): list, show, create, edit and
      # delete; staff hide, unhide and change the Host; and a draft Pool's
      # games and the franchises and collections to build one from. The
      # fixed paths precede the resource so they are never read as an id.
      post "challenges/pool_preview", to: "challenges#pool_preview"
      get  "challenges/pool_sources", to: "challenges#pool_sources"
      resources :challenges, only: %i[index show create update destroy] do
        member do
          post "hide"
          post "unhide"
          put "host", action: :change_host
          put "tint", action: :change_tint
          get "pool_progress"
        end
      end
      # Pool Proposals (ticket api#447): members propose games for a Pool;
      # the Host or a Moderator accepts or declines.
      get  "challenges/:challenge_id/pool_proposals", to: "challenge_pool_proposals#index"
      post "challenges/:challenge_id/pool_proposals", to: "challenge_pool_proposals#create"
      post "challenges/:challenge_id/pool_proposals/:id/accept", to: "challenge_pool_proposals#accept"
      post "challenges/:challenge_id/pool_proposals/:id/decline", to: "challenge_pool_proposals#decline"
      # List notices (ticket api#448): a Core Game left the linked Game List;
      # whoever may edit the Challenge removes it from the Pool or keeps it.
      post "challenges/:id/list_notices/:notice_id/remove", to: "challenges#resolve_list_notice",
        defaults: { resolution: "remove" }
      post "challenges/:id/list_notices/:notice_id/keep", to: "challenges#resolve_list_notice",
        defaults: { resolution: "keep" }
      # Runs (ticket #378): start one of a Challenge, list a Challenge's
      # Runs, read, abandon and delete one; a member's Runs are under users.
      # A slot move (ticket #381) puts a game of a Slots Run in another year.
      get  "challenges/:challenge_id/runs", to: "challenge_runs#challenge_index"
      post "challenges/:challenge_id/runs", to: "challenge_runs#create"
      get    "challenge_runs/:id",           to: "challenge_runs#show"
      post   "challenge_runs/:id/abandon",   to: "challenge_runs#abandon"
      post   "challenge_runs/:id/slot_move", to: "challenge_runs#slot_move"
      post   "challenge_runs/:id/past_pick", to: "challenge_runs#past_pick"
      get    "challenge_runs/:id/past_play", to: "challenge_runs#past_play"
      delete "challenge_runs/:id",           to: "challenge_runs#destroy"
      # Editions of an Assignment Challenge (ticket #383): list, read, and
      # sign up for one or withdraw before its cutoff.
      get    "challenges/:challenge_id/editions", to: "challenge_editions#index"
      get    "challenge_editions/:id",            to: "challenge_editions#show"
      post   "challenge_editions/:id/signup",     to: "challenge_editions#sign_up"
      delete "challenge_editions/:id/signup",     to: "challenge_editions#withdraw"
      get    "challenge_editions/:id/santa",      to: "challenge_editions#santa"
      put    "challenge_editions/:id/santa/pick", to: "challenge_editions#pick"
      put    "challenge_editions/:id/signup_post", to: "challenge_editions#signup_post"
      # Challenge Activity (spec api#421, ticket api#424): the club-wide feed
      # of recent Challenge happenings for the dashboard panel.
      get    "challenge_activity",                to: "challenge_activity#index"
      # Game Lists (spec api#442, ticket api#446): members' and the club's
      # lists of games, and each list's entries by game id. The fixed
      # `entries/order` precedes the entry routes so it is never read as a
      # game id.
      resources :game_lists, only: %i[index show create update destroy] do
        member do
          put    "entries/order",    action: :order
          post   "entries/:game_id", action: :add_entry
          patch  "entries/:game_id", action: :update_entry
          delete "entries/:game_id", action: :remove_entry
        end
      end
    end
  end
end
