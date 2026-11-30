# frozen_string_literal: true

# The club pages around the games: Feature Flags, News, the Feedback Board,
# the Roadmap, Giveaway keys, the Club Codex, Patch Notes and live events. All
# fake, written by the seeded members about the real seeded games.
#
# Left out because they need Discord or uploads: News images (Discord CDN
# addresses that expire; link previews use B2 covers instead), Codex images
# and Feedback screenshots (B2 uploads), and release announcements (the bot
# schedules them from releases). Nothing here queues a bot job.
puts "Seeding community pages..."

rng = DevSeed.rng("community")
members = DevSeed.members.values
games = DevSeed.released
admin = DevSeed.admin
member = ->(username) { DevSeed.member(username) }
# Discord-shaped ids for rows the bot would normally fill: one block per
# table, so ids never collide across re-runs or sections.
snowflake = ->(block, index) { format("15%02d%014d", block, index) }

# --- Feature Flags -----------------------------------------------------------
# A Feature with no row reads as Preview, which only staff see. Set them all
# Live so any seeded account sees the whole site, except the two newest,
# left in Preview to show the Preview badge and the staff toggle.
preview_features = %w[roadmap themes]
Features.keys.each do |key|
  FeatureFlag.change!(key, preview_features.include?(key) ? "preview" : "live", by: FeatureFlag::SYSTEM,
    reason: "Development seed")
end

# --- Theme releases ------------------------------------------------------------
# The migration seeds these rows, but a DB loaded from schema.rb has none, so
# Aero would read as unreleased. Release them as the migration does, the
# club default included (Themes.release! never writes the default's row).
ThemeRelease.insert_all(%w[monthly-issue aero].map { |key| { theme_key: key, released_by: ThemeRelease::SYSTEM, released_at: Time.current } },
  unique_by: :theme_key)

# --- News --------------------------------------------------------------------
# Link previews to the real games' IGDB pages, using their B2 covers as the
# preview image. Spread over three weeks, a few posted today so the
# "posted today" counts and the Catch-up view have something new.
news_headlines = {
  "announcements" => [ "New trailer drops for %s", "%s gets a surprise remaster announcement", "First gameplay look at %s" ],
  "releases" => [ "%s 1.2 patch is out with a new difficulty mode", "%s is on sale this weekend", "%s arrives on Switch" ],
  "emulation" => [ "Fan translation of %s reaches 1.0", "Preservation group dumps the %s prototype" ],
  "industry" => [ "Studio behind %s announces layoffs", "%s passes five million copies sold" ],
  "hardware" => [ "%s runs at 60fps on the new handheld", "Controller support patch for %s" ],
  "rumours" => [ "Rumour: %s sequel in development", "Leak hints at a %s collection" ],
  "general" => [ "Ten years of %s: a retrospective", "Why %s's combat still holds up" ]
}
news_channel = snowflake.call(1, 0)
news_index = 0
news_headlines.each do |category, headlines|
  headlines.each do |headline|
    news_index += 1
    game = games[(news_index * 7) % games.size]
    author = members[news_index % members.size]
    posted_at = news_index <= 3 ? news_index.hours.ago : (news_index * 13).hours.ago
    item = NewsItem.find_or_initialize_by(message_id: snowflake.call(2, news_index))
    item.update!(
      channel_id: news_channel, author_id: author.user_id, author_name: author.global_name,
      category_key: category, picked_category_key: category, origin: "live", posted_at: posted_at,
      comment: news_index.even? ? "Thoughts? This one's been on my radar for a while." : nil,
      link_url: game.igdb_url.presence || "https://www.igdb.com/games/#{game.slug}",
      link_title: format(headline, game.title), link_site_name: "IGDB",
      link_description: game.description.to_s.truncate(200).presence,
      link_image_url: game.cover_url
    )
  end
end
# One imported item staff have not sorted yet: only staff see it.
NewsItem.find_or_initialize_by(message_id: snowflake.call(2, 999)).update!(
  channel_id: news_channel, author_id: admin.user_id, author_name: admin.global_name, origin: "import",
  category_key: nil, posted_at: 400.days.ago, link_url: "https://example.com/old-news",
  link_title: "An old imported post nobody has sorted yet"
)

# --- Feedback Board ----------------------------------------------------------
# [key, kind, status, title, details, filer, upvoters]. The key is the
# natural key: titles are unique here.
feedback_rows = [
  [ "feature_request", "approved", "Show HLTB times on the game page", "A main-story estimate next to the release date.", "lore_reader", 9 ],
  [ "feature_request", "approved", "Let me sort my backlog by length", "Shortest first when I want something quick.", "backlog_slayer", 7 ],
  [ "suggestion", "pending", "Bigger covers on the GOTM history page", "The tiles are tiny on a phone.", "dice_goblin", 4 ],
  [ "feature_request", "pending", "Export my collection to CSV", nil, "loot_hoarder", 3 ],
  [ "suggestion", "pending", "Remind me the day voting closes", "A DM on the last day would be enough.", "night_owl", 6 ],
  [ "bug_report", "pending", "Now Playing note cuts off emoji", nil, "couch_coop", 1 ],
  [ "bug_report", "approved", "Review score shows twice after editing", nil, "crit_fisher", 2 ],
  [ "feature_request", "rejected", "Add a chat to the website", "Like Discord but on the site.", "random_encounter", 0 ],
  [ "suggestion", "withdrawn", "Rename Non-RPG GOTM", nil, "speedrunner", 0 ],
  [ "feature_request", "approved", "Franchise progress bars", "How much of a series I've finished.", "map_completer", 11 ]
]
feedback = feedback_rows.each_with_index.to_h do |(kind, status, title, details, filer, upvotes), index|
  user = member.call(filer)
  created_at = (40 - (index * 3)).days.ago
  record = RpgClubFeedback.find_or_initialize_by(title: title)
  bug = kind == "bug_report"
  record.update!(
    kind: kind, status: status, details: details, created_by: user.user_id, created_by_name: user.global_name,
    created_at: created_at,
    where: bug ? "website" : nil,
    what_happened: bug ? "It showed the wrong thing." : nil,
    expected: bug ? "It should show the right thing." : nil,
    steps: bug ? "1. Open the page\n2. Look closely" : nil,
    reviewed_by: status == "pending" ? nil : admin.user_id,
    reviewed_at: status == "pending" ? nil : created_at + 2.days,
    target_repo: status == "approved" ? "TheRPGClub/TheRPGClub-www" : nil,
    rejection_reason: status == "rejected" ? "Discord already does this well; the site links to it." : nil,
    # The first approval is Done: its issue closed.
    done_at: index.zero? ? 5.days.ago : nil
  )
  members.reject { |voter| voter == user }.first(upvotes).each do |voter|
    RpgClubFeedbackUpvote.find_or_create_by!(feedback: record, user_id: voter.user_id)
  end
  [ title, record ]
end
# A duplicate points at the request it repeats.
RpgClubFeedback.find_or_initialize_by(title: "Sort backlog by HowLongToBeat").update!(
  kind: "feature_request", status: "duplicate", duplicate_of: feedback.fetch("Let me sort my backlog by length"),
  created_by: member.call("fast_travel").user_id, created_by_name: "Fast Travel",
  reviewed_by: admin.user_id, reviewed_at: 3.days.ago
)

# --- Roadmap -----------------------------------------------------------------
# [name, blurb, target_date, precision, reached, items]; an item is
# [title, blurb, area, shipped, feedback title].
roadmap = [
  [ "Foundations", "The website catches up with the bot.", 8.months.ago.to_date, "month", true, [
    [ "Game pages", "Every game in GameDB gets its own page.", "website", true, nil ],
    [ "Voting on the website", "Nominate and vote for GOTM without Discord.", "both", true, nil ]
  ] ],
  [ "Community", "Places to talk about games, not just log them.", 1.month.ago.to_date, "month", true, [
    [ "Reviews", "Write, revise and share reviews.", "website", true, nil ],
    [ "News Hub", "The news channel, sorted and searchable.", "both", true, nil ],
    [ "Franchise progress", "See how far through a series you are.", "website", true, "Franchise progress bars" ]
  ] ],
  [ "Playtime", "Know how long things take before you start.", 2.months.from_now.to_date, "quarter", false, [
    [ "HLTB times", "HowLongToBeat estimates on every game.", "website", false, "Show HLTB times on the game page" ],
    [ "Backlog by length", "Sort the backlog by how long it takes.", "website", false, "Let me sort my backlog by length" ],
    [ "Voting reminders", "A DM before voting closes.", "bot", false, nil ]
  ] ],
  [ "Someday", "Ideas we like but have not planned.", nil, "tba", false, [
    [ "Club stats", "A yearly look back at what the club played.", "both", false, nil ]
  ] ]
]
roadmap.each_with_index do |(name, blurb, target, precision, reached, items), position|
  milestone = RoadmapMilestone.find_or_initialize_by(name: name)
  milestone.update!(blurb: blurb, target_date: target, date_precision: precision, position: position + 1,
    reached_at: reached ? target.to_time : nil)
  items.each_with_index do |(title, item_blurb, area, shipped, feedback_title), item_position|
    item = RoadmapItem.find_or_initialize_by(milestone: milestone, title: title)
    item.update!(blurb: item_blurb, area: area, position: item_position + 1,
      shipped_at: shipped ? (milestone.reached_at || 1.week.ago) - item_position.days : nil)
    next unless feedback_title

    RoadmapItemFeedback.find_or_create_by!(feedback: feedback.fetch(feedback_title)) { |link| link.item = item }
  end
end

# --- Giveaways ---------------------------------------------------------------
# Keys donated by members for real games: about two thirds still on the
# shelf, the rest claimed. The key strings are plainly fake.
key_platforms = %w[Steam Steam Steam GOG PS5 Switch]
key_regions = %w[Global Global Global EU NA]
games.sample(18, random: rng).each_with_index do |game, index|
  donor = members[(index * 5) % members.size]
  claimed = (index % 3) == 2
  claimant = members[((index * 5) + 7) % members.size] if claimed
  RpgClubGameKey.find_or_initialize_by(key_value: format("SEED%02d-XXXXX-XXXXX-DEVKEY", index + 1)).update!(
    game_title: game.title, gamedb_game_id: game.game_id, donor_user_id: donor.user_id,
    platform: key_platforms[index % key_platforms.size], region: key_regions[index % key_regions.size],
    donor_notify_on_claim: index.even?,
    claimed_by_user_id: claimant&.user_id, claimed_at: claimed ? (index + 1).days.ago : nil,
    created_at: (index + 10).days.ago
  )
end

# --- Club Codex --------------------------------------------------------------
# History Events, Lore Entries and Fun Facts, keyed on their title (or body,
# for untitled Fun Facts). `<@id>` tokens become mentions on save.
mention = ->(username) { "<@#{member.call(username).user_id}>" }
history = [
  [ "The club is founded", "founding", Date.new(2019, 3, 1), "month",
    "#{mention.call('dev_admin')} opens a small server for people finishing RPGs together." ],
  [ "First Game of the Month", "milestone", Date.new(2019, 4, 1), "day",
    "The first GOTM vote: #{games.first.title} wins by a single vote." ],
  [ "New moderators", "staff", Date.new(2021, 1, 1), "year",
    "#{mention.call('tavern_keeper')} and #{mention.call('mana_potion')} join the mod team." ],
  [ "The website opens", "platform", Date.new(2026, 6, 15), "day",
    "Voting, collections and backlogs move onto the website." ],
  [ "Spoiler rules", "rules", Date.new(2022, 9, 1), "month", "Spoiler tags become mandatory for the current GOTM." ]
]
lore = [
  [ "The Great Backlog Purge", "Every January #{mention.call('backlog_slayer')} deletes half their backlog and nobody believes it will stick." ],
  [ "The Chocobo Incident", "#{mention.call('chocobo_rider')} once spent a whole GOTM month breeding a golden chocobo and never finished the game." ],
  [ "Hollow nominations", "Some games get nominated every single month. Members keep a tally." ]
]
fun_facts = [
  "#{mention.call('speedrunner')} has finished more GOTMs than anyone, mostly in one sitting.",
  "The most nominated series in club history is Final Fantasy.",
  "#{mention.call('night_owl')} has never once voted before midnight.",
  "Over half the club owns a game they have nominated but never played."
]
author_for = ->(index) { members[(index * 3) % members.size].user_id }
codex = {}
history.each_with_index do |(title, kind, occurred_on, precision, body), index|
  entry = CodexEntry.find_or_initialize_by(part: CodexEntry::HISTORY_EVENT, title: title)
  entry.update!(kind: kind, occurred_on: occurred_on, date_precision: precision, body: body, author_user_id: admin.user_id)
  codex[title] = entry
end
lore.each_with_index do |(title, body), index|
  entry = CodexEntry.find_or_initialize_by(part: CodexEntry::LORE_ENTRY, title: title)
  entry.update!(body: body, author_user_id: author_for.call(index))
  codex[title] = entry
end
fun_facts.each_with_index do |body, index|
  entry = CodexEntry.find_or_initialize_by(part: CodexEntry::FUN_FACT, body: body)
  entry.update!(author_user_id: author_for.call(index + 3), last_shown_at: index.zero? ? 1.day.ago : nil)
end
[ [ "The club is founded", "First Game of the Month" ], [ "The Great Backlog Purge", "Hollow nominations" ] ]
  .each do |a, b|
    CodexEntryLink.find_or_create_by!(CodexEntryLink.pair(codex.fetch(a).id, codex.fetch(b).id))
  end

# --- Patch Notes -------------------------------------------------------------
# Published Patches (one posted to Discord), a draft, and Pending Changes in
# each state: covered by a Patch, open, and dismissed. Patches are keyed on
# their title; the database numbers them.
paragraph = ->(text) { { "type" => "p", "children" => [ { "text" => text } ] } }
heading = ->(text) { { "type" => "h2", "children" => [ { "text" => text } ] } }
bullets = lambda do |lines|
  { "type" => "ul", "children" => lines.map { |line| { "type" => "li", "children" => [ { "type" => "lic", "children" => [ { "text" => line } ] } ] } } }
end
patches = [
  [ "The Franchise update", 20.days.ago, true, "A big one for series fans.",
    { "New" => [ "Franchise pages", "Franchise progress on your profile" ], "Fixed" => [ "Covers missing on some lists" ] } ],
  [ "Reviews, revised", 9.days.ago, false, "Reviews can now be drafted and revised.",
    { "New" => [ "Review drafts", "Review history" ], "Improved" => [ "Faster game search" ] } ],
  [ "Next week (draft)", nil, false, "Work in progress for next week.", { "New" => [ "Themes" ] } ]
]
patch_records = patches.map.with_index do |(title, published_at, posted, intro, sections), index|
  rich = [ paragraph.call(intro) ] + sections.flat_map { |name, lines| [ heading.call(name), bullets.call(lines) ] }
  text = ([ intro ] + sections.flat_map { |name, lines| [ "## #{name}", *lines.map { |line| "- #{line}" } ] }).join("\n")
  patch = Patch.find_or_initialize_by(title: title)
  patch.assign_attributes(
    rich_body: rich, body: text, cut_body: text,
    status: published_at ? Patch::PUBLISHED : Patch::DRAFT, published_at: published_at,
    post_channel_id: posted ? snowflake.call(3, 0) : nil, post_message_id: posted ? snowflake.call(3, index + 1) : nil,
    posted_at: posted ? published_at + 1.hour : nil
  )
  patch.save!
  patch
end
pending = [
  [ "api", 900, "feat", "feat(api): franchise pages", "1.4.0", "Franchises have their own pages.", 0, nil ],
  [ "www", 900, "feat", "feat(www): franchise progress", "1.5.0", "See how much of a series you've finished.", 0, nil ],
  [ "www", 901, "fix", "fix(www): missing covers on lists", "1.5.1", nil, 0, nil ],
  [ "api", 905, "feat", "feat(api): review drafts and revisions", "1.5.0", "Draft a review and revise it later.", 1, nil ],
  [ "bot", 910, "perf", "perf(bot): faster game search", "2.6.1", nil, 1, nil ],
  [ "www", 915, "feat", "feat(www): themes", "1.6.0", "Pick a theme for the site.", nil, nil ],
  [ "api", 916, "fix", "fix(api): vote counts hidden while voting", "1.5.2", nil, nil, nil ],
  [ "www", 917, "chore", "chore(www): bump dependencies", "1.6.0", nil, nil, 2.days.ago ]
]
pending.each do |(repo, number, type, title, version, note, patch_index, dismissed_at)|
  PendingChange.find_or_initialize_by(repo: repo, pr_number: number).update!(
    change_type: type, title: title, version: version, patch_note: note,
    patch: patch_index && patch_records[patch_index], dismissed_at: dismissed_at
  )
end

# --- Live events ---------------------------------------------------------------
# Events the bot already made, and one it failed to; no bot job is queued.
[
  [ "GOTM kickoff stream", 3.days.from_now, "created" ],
  [ "Backlog clear-out co-working", 10.days.from_now, "created" ],
  [ "Retro night", 6.days.from_now, "failed" ]
].each_with_index do |(topic, starts_at, status), index|
  event = LiveEvent.find_or_initialize_by(topic: topic)
  next if event.persisted? # starts_in_future only holds on the first run

  made = status == "created"
  event.update!(
    starts_at: starts_at.change(hour: 20), ends_at: starts_at.change(hour: 22), status: status,
    created_by_user_id: admin.user_id, image_url: games[index * 11].art_url || games[index * 11].cover_url,
    discord_thread_id: made ? snowflake.call(4, index + 1) : nil,
    discord_event_id: made ? snowflake.call(5, index + 1) : nil
  )
end

puts "  #{NewsItem.count} news items, #{RpgClubFeedback.count} feedback, #{RoadmapItem.count} roadmap items, " \
     "#{RpgClubGameKey.count} game keys, #{CodexEntry.count} codex entries, #{Patch.count} patches, " \
     "#{PendingChange.count} pending changes, #{LiveEvent.count} live events, #{FeatureFlag.count} feature flags"
