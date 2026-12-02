# The RPG Club

The club's backend: members, their games, club voting, and the Achievement Hub that mirrors members' achievements from external platforms.

## Membership

**Member**:
A person in the club's Discord server who has signed in to the website. Only Members can see the members' area of the website.
_Avoid_: User, account

**Visitor**:
Anyone on the website who is not a Member: someone not signed in, or someone signed in with Discord who is not in the club's Discord server. Visitors see the public front page and are invited to join the server.
_Avoid_: Guest, non-member, anonymous user

**Theme**:
The look a Member chooses for the website, from colours and type to the shape of every control; the site's pages and what they do stay the same in every Theme. Visitors, and Members who have not chosen, see the club's default Theme. A Member's Theme follows them to every device. The Themes Feature decides who can choose one other than the default; a Theme the Member can't currently use stays chosen and returns when they can.
_Avoid_: Skin, style, dark mode, appearance

**Released Theme**:
A Theme every Member may choose once the Themes Feature is Live. Admins and Superadmins release a Theme, and can unrelease it, from the Staff desk; the club's default Theme is always released. A Theme that is not yet released can be chosen only by staff, so a new Theme can be tried on the real site before Members see it. Unreleasing a Theme keeps every Member's choice of it, which returns when it is released again.
_Avoid_: Live theme, public theme, beta theme

**Pinned Page**:
A page of the website that a Member has put at the top of their own sidebar so it is one click away. A Pinned Page is still listed in its usual place. Members who have pinned nothing see the club's default Pinned Pages, and a Pinned Page that the Member cannot currently see stays pinned and returns when they can.
_Avoid_: Favourite, shortcut, bookmark

**Dashboard Panel**:
One block of recent club or personal activity that a Member chooses to show on their own dashboard, below the current issue, in the order they choose. Members who have changed nothing see the club's default Dashboard Panels. A Dashboard Panel belonging to a Feature the Member cannot currently see stays chosen and returns when they can. A Dashboard Panel is not a Pinned Page: pins decide where a Member can go, panels show what is happening.
_Avoid_: Widget, card, tile, module

**Share Card**:
The image, title and description a chat app or social site shows when someone posts a link to the website. It looks like the public front page and shows the GOTM and NR-GOTM winners of the latest decided round; it changes only when a round is decided. Every link to the website shares the same Share Card.
_Avoid_: Embed, OG image, link preview, thumbnail

## Achievement Hub

**Provider**:
An external platform that awards achievements: RetroAchievements, Steam or PlayStation Network.
_Avoid_: Service, platform, source

**Linked Account**:
A member's identity on one Provider, claimed by the member and used to sync their achievements. At most one member may claim a given Provider identity.
_Avoid_: Social, connection, integration

**Achievement**:
A single goal defined by a Provider for a game, shared by every member. PSN trophies are Achievements whose tier is bronze, silver, gold or platinum.
_Avoid_: Trophy (except when naming a PSN tier), badge, cheevo

**Achievement Set**:
The full list of Achievements a Provider defines for one title. A game may have several Achievement Sets (e.g. separate PS4 and PS5 lists).
_Avoid_: Trophy list, game (when meaning the Provider's list)

**Unlock**:
The fact that a member earned an Achievement, and when. RetroAchievements Unlocks are either hardcore or softcore.
_Avoid_: Earn, award, achievement (when meaning the member's earning of it)

**Rarity**:
The share of a Provider's players who have unlocked an Achievement, as reported by that Provider.
_Avoid_: Earn rate, percentage

**Completion**:
A member having unlocked every Achievement in an Achievement Set.
_Avoid_: 100%, finish, Game Completion (a different thing)

**Mastery**:
A RetroAchievements Completion where every Unlock is hardcore.
_Avoid_: Hardcore completion

**Platinum**:
The PSN Achievement awarded for unlocking all others in its set; a highlight on its own.

**Highlight**:
An Unlock worth announcing: a Platinum, the Unlock that produces a Completion or Mastery, or any Unlock rarer than 5%.
_Avoid_: Milestone, notable

**Backfill**:
The first, full import of a newly Linked Account's played history. Backfilled Unlocks are never announced.
_Avoid_: Initial sync, full import

**Sync Window**:
A scheduled period in which every Linked Account is checked for new Unlocks, after which the hub stays idle.
_Avoid_: Refresh, poll

## Games

**Game Completion**:
A member's record that they finished a game, with how thoroughly (main story, main story plus side content, or completionist), when they started (optional) and finished. Distinct from an Achievement Hub Completion.
_Avoid_: Completion (unqualified), beat, finish

**Playtime**:
How long a member has played one GameDB game, added up across every source: each Provider that reports it and the time the member enters themselves. A Game Completion's final playtime is a separate figure, fixed when the member finished.
_Avoid_: Hours, time played (as a stored figure), duration

**Manual Playtime**:
Time a member records for a game themselves, against one platform, for play no Provider reports, such as a Switch save file or an old note. The member can set its total or add time to it, and it adds to the Provider figures.
_Avoid_: Override, correction, logged hours

**Playthrough**:
One run of a game by a member, measured as the Playtime gained since it started, unless the member sets its total by hand. A member has at most one open Playthrough per game; logging a Game Completion closes it, and its time becomes that Completion's final playtime.
_Avoid_: Run (that is a Challenge term), session, attempt

**Release**:
A GameDB game coming out on one platform in one region. Its date is known to a Date Precision.
_Avoid_: Launch, release date (when meaning the whole record)

**Date Precision**:
How exactly a Release's or a Milestone's date is known: an exact day, a month, a quarter, a year, or not yet announced (TBA).
_Avoid_: Date format, accuracy

**IGDB Release**:
A Release that comes from IGDB. Refreshing the game from IGDB keeps it in step: its date can move, and it can be removed.
_Avoid_: Auto release, imported release

**Manual Release**:
A Release added by staff or by an import from another source. Refreshing from IGDB never changes or removes it.
_Avoid_: Custom release, user release

**Release Calendar**:
The members' view of GameDB Releases ordered by date, upcoming by default, with past months available to browse. Only games in GameDB appear on it.
_Avoid_: Release schedule, upcoming games, launch calendar, calendar (unqualified: Challenges have their own)

**Upcoming Release**:
One entry on the Release Calendar: one game together with every Release it has on the same date, across platforms and regions.
_Avoid_: Calendar entry, event

**Hidden Platform**:
A platform a Member has chosen to leave out of their own Release Calendar and Upcoming Releases panel. It changes only what that Member sees; the club's release posts are unaffected.
_Avoid_: Platform filter, muted console, blocked platform

**Alternate Version**:
Another GameDB game that is the same game in a different edition, port or remaster. Alternate Versions are linked so each one's page points to the others.
_Avoid_: Variant, edition (when meaning the linked record), duplicate

**Game Thread**:
A Discord thread linked to a GameDB game as a place where the club discusses it.
_Avoid_: Discussion, channel, forum post

**Featured Video**:
The one video staff choose to represent a game on its page.
_Avoid_: Trailer (it need not be one), embed

**Review**:
A Member's rating of one Game, optionally with a written take and a scorecard. A Member has at most one Review per Game.
_Avoid_: Rating (when meaning the whole Review), post

**Draft**:
A Review or Revision its author has started but not yet published. Only its author and Admins can see it, and it may not have a score yet.
_Avoid_: Unshared, private, hidden review

**Published**:
A Review or Revision every Member can read, dated from the moment its author published it. A Published Review never goes back to being a Draft; its author can revise it or delete it.
_Avoid_: Shared, public, live (Live is a Feature Flag state)

**Revision**:
A dated return to a Published Review, such as after a second playthrough, with its own score and optionally its own written take. The earlier take stays readable beneath it, and the latest Revision's score becomes the Review's score.
_Avoid_: Edit, update, version

**Edit**:
A correction to a Published Review or Revision that changes it in place without recording a change of opinion. An Edit may change the score only in the first 7 days after publishing; after that, a new score needs a Revision. A late Edit is marked as edited.
_Avoid_: Revision, update

**Review Feed**:
Every Member's Published Reviews and Revisions across all Games, newest first.
_Avoid_: Review index, timeline, activity

**Game List**:
A named list of GameDB games a member puts together around any theme, such as their top 10 games of all time or the Soulslike games. Its owner shows it ranked, alphabetically or by when each game was added, and keeps it visible to members or private. The club can own Game Lists too. A member can turn a Game List into a Challenge so others play the games with them; the club takes over a Game List that feeds a Challenge when its owner deletes it or makes it private.
_Avoid_: Collection (a member's owned games), backlog, playlist

**Franchise**:
A broad grouping of GameDB games under one brand, such as Final Fantasy. A game can belong to several Franchises. Regulars and above can change which games belong to one.
_Avoid_: Series (that is narrower), brand, IP

**Series**:
A narrower grouping of GameDB games that come from IGDB, such as the Final Fantasy VII compilation. A game belongs to at most one Series.
_Avoid_: Collection (a member's owned games), franchise

**Mainline**:
A mark on a game within a Franchise saying it is one of the Franchise's main entries rather than a spin-off. A game can be Mainline in one Franchise and not in another.
_Avoid_: Main series, canon, numbered entry

**Conquered**:
A member has Conquered a Franchise once they hold a Game Completion for every Mainline game in it. It needs no Challenge or Game List, and a Franchise stays Conquered when Mainline games are added later.
_Avoid_: Franchise Completion, cleared, finished, mastered

**Add-on**:
A GameDB game that extends another game, such as DLC or an expansion. Its parent comes from IGDB, or is set by hand on the Franchise editor by Regulars and above, which IGDB re-imports then keep. A parent must have an IGDB id and can't be an Add-on itself. Add-ons are shown under their parent game and never join a Pool unless picked by hand.
_Avoid_: DLC (as the general term), expansion (as the general term)

**Spin-off**:
A game in a Franchise that is neither Mainline nor an Add-on. The API keeps the key `other` for it; clients label it Spin-offs.
_Avoid_: Other, side game, non-mainline

**Platform**:
A system games come out on, such as the PS2, the Switch, Windows or the Game Boy Advance. Each one stands alone: the PS4 and PS5 are separate Platforms, with no family grouping them.
_Avoid_: Console (PC and mobile are Platforms too), system, hardware

**Company**:
A business that develops or publishes GameDB games, such as FromSoftware or Square Enix. A Company is linked to a game as its Developer, its Publisher or both. Companies that succeeded one another, such as Square and Square Enix, stay separate.
_Avoid_: Studio, publisher (that is a role, not the Company)

**Library**:
Every GameDB game released on a Platform, or developed or published by a Company, leaving out Add-ons. A game counts toward a member's Platform Library only when their Game Completion or Playtime was recorded on that Platform; for a Company any Game Completion counts. Games not yet released there are shown as upcoming but stay out of the Library until they are.
_Avoid_: Catalogue, Collection (a member's owned games), backlog

## Community

**Feedback**:
Something a member tells the club about its bot or website. Each piece of Feedback is exactly one kind: a Feature Request, a Suggestion or a Bug Report. Staff can change the kind on review. Pending until staff approve it (it becomes a GitHub issue), reject it with a reason, or mark it a Duplicate, or until its author withdraws it. Approved Feedback is Done once its GitHub issue is closed.
_Avoid_: Ticket, report (when meaning any kind), request (when meaning any kind)

**Feature Request**:
Feedback asking for something the bot or website does not do yet.
_Avoid_: New feature, idea

**Suggestion**:
Feedback asking to change something the bot or website already does.
_Avoid_: Improvement, idea, request

**Bug Report**:
Feedback saying something in the bot or website is broken: it does not do what it is meant to.
_Avoid_: Issue (that is GitHub's), bug ticket

**Duplicate**:
Feedback that staff close because it says the same thing as earlier Feedback, the original. Its upvotes move to the original, each member counted once.
_Avoid_: Merge, dupe

**Feedback Board**:
The members-only list of Feedback, ranked by member upvotes. On a Bug Report an upvote reads "I hit this too".
_Avoid_: Suggestion Board, roadmap

## Members

**Birth Date**:
The date of birth a member enters on their own profile, if they choose to. The year is optional: a Birth Date without one is a Birthday alone, and counts as having no birth year. Only the member and staff see the full date. Other members see the day and month only as a Birthday the member chose to share, and the year only through a Run that starts at the member's birth year, which the member is told before starting it. A member can set or change it at most twice in a calendar month, counting the first time they enter it; staff can change it at any time.
_Avoid_: Birthday (when meaning the full date), age, DOB

**Regular**:
A member holding the club's regulars role in Discord, trusted to add to the club's shared records without staff review.
_Avoid_: Veteran, trusted member

**Birthday**:
The day and month of a member's Birth Date. The club celebrates it only if the member chooses to share it; until then nobody but the member and staff sees it. Sharing never reveals the year or the member's age. Birthdays are a utility, not a Feature: the only way to switch one off is for its member to stop sharing it.
_Avoid_: Birth Date (when meaning only the day and month), anniversary, cake day

**Club day**:
A calendar day in the club's time zone, America/New_York. Challenge dates, the Birth Date change limit and Birthdays all count in club days, so a day starts and ends at midnight New York time whatever the member's own time zone.
_Avoid_: Server day, UTC day

**Birthday Post**:
The bot's one message on a club day that greets every member whose shared Birthday it is. A member gets at most one Birthday Post a calendar year, however their Birth Date changes; a 29 February Birthday is celebrated on 28 February in other years.
_Avoid_: Birthday reminder, birthday announcement

**Upcoming Birthdays**:
The shared Birthdays falling in the next 30 days, as members see them on the website and through the bot.
_Avoid_: Birthday calendar, birthday list

## Staff

**Admin**:
A member holding the club's admins role in Discord.
_Avoid_: Administrator (the Discord permission), owner

**Moderator**:
A member holding the club's moderators role in Discord.
_Avoid_: Mod (in written docs), staff (when meaning only moderators)

**Superadmin**:
A member holding the club's dev role, trusted with actions that speak for the bot or change other members' records.
_Avoid_: Owner, root, dev (when meaning the permission level rather than the role)

## Features

**Feature**:
A part of the club's bot and website that staff turn on and off as one unit, covering its pages, commands and automated posts wherever they appear. Utilities such as the dashboard, profiles and staff tools are not Features.
_Avoid_: Module, section, area

**Core Feature**:
A Feature members cannot hide with a Feature Preference because the club depends on it: the game index, voting and GOTM (including the GOTY Vote), and each member's backlog, collection, now playing and completions.
_Avoid_: Required feature, default feature

**Feature Flag**:
The staff setting that decides who can use a part of the club's bot and website. It is always in one of three states: Off, Preview or Live. Only Admins and Superadmins can change it.
_Avoid_: Toggle, switch, setting, flag (when meaning a Feature Preference)

**Off**:
The Feature Flag state in which nobody can use the feature, staff included, and its automated activity is paused.
_Avoid_: Disabled, killed

**Preview**:
The Feature Flag state in which only Admins and Superadmins can use the feature, and anything it would post publicly goes to a staff test channel instead.
_Avoid_: Beta, staff-only, hidden

**Live**:
The Feature Flag state in which every member can use the feature.
_Avoid_: Public, enabled, on

**Feature Preference**:
A member's choice to hide a Live Feature that is not a Core Feature from their own view of the website. It removes the Feature everywhere it appears for them, including its sections inside other pages, but never blocks a direct link to it, and it can never make visible a Feature that its Feature Flag hides.
_Avoid_: Feature flag, setting, opt-out

## News Hub

**News Hub**:
The Feature that gathers the game news members post in Discord into one place on the website, where members filter it by News Category.
_Avoid_: News feed, news page, game news (when meaning the Feature)

**News Channel**:
The single Discord channel where members share game news, and where discussion of a piece of news happens in a thread on the member's message.
_Avoid_: Game news channel, main channel, feed, Game News Archive (retired: the News Channel is the same channel, reopened)

**News Item**:
A message a member posted in the News Channel that carries a link, an image, or both, or one the bot posted there for a member who shared news through the bot. A member's text alongside it is their comment on the news. Messages with text only, and messages a bot posts on its own account, are never News Items.
_Avoid_: Article, post, story, news (as a countable noun)

**News Category**:
One of the fixed kinds of news the club sorts News Items into. Every News Item belongs to exactly one News Category, which the bot picks when the item is posted (or staff assigned during the News Import) and which can be corrected afterwards.
_Avoid_: Tag, topic, thread (when meaning the kind of news)

**News Copy**:
The bot's copy of a News Item in the thread of the item's News Category. It links back to the News Item, where discussion happens, and follows it when the item is edited, deleted or moved to another category. A News Copy is never a News Item.
_Avoid_: Repost, mirror, crosspost

**News Category Preference**:
A member's choice to leave a News Category out of their own default view of the News Hub. It affects only the website, and never stops the member from viewing that category when they ask for it.
_Avoid_: Mute, unfollow, filter (when meaning the saved choice)

**News Mark**:
The moment up to which a member has seen the News Hub's News Items: those listed after it (given a News Category, so members could first see them; not when they were posted, so one recorded late is still new) are new to them. It is per member, on the website only, and set by the website when the member leaves the News page or chooses Mark all seen; it only moves forward. It is never per-item read state.
_Avoid_: Unread, read state, last visit

**News Import**:
The one-time move of the messages posted in the News Channel before the News Hub launched into the News Hub as News Items, each keeping its original author and date. An imported News Item stays hidden until staff assign its News Category.
_Avoid_: Backfill (that is the Achievement Hub's term), migration, re-post

## Challenges

**Challenge**:
A themed goal a member sets for the club, such as playing a game from every year they have been alive or playing Final Fantasy games through the autumn. Other members take part by starting a Run. Every Challenge has exactly one Challenge Format.
_Avoid_: Event, quest, marathon

**Host**:
The member who runs a Challenge, or the club itself for a Challenge staff run in the club's name. Any member can host a Slots or Pool Challenge; only staff create Assignment Challenges. A Challenge keeps its Host if the Host leaves, and staff can hand it to another Host.
_Avoid_: Owner, organiser, creator

**Run**:
One member's attempt at a Challenge, with its own progress. It is shown on the Challenge's page and on the member's profile.
_Avoid_: Entry, attempt, participation

**In Progress**:
A game that counts toward a Run because it is in the member's Now Playing. It shows the member is playing it but never fills a slot or finishes an Assignment.
_Avoid_: Started, active

**Cleared**:
A game that counts toward a Run because the member logged a Game Completion for it. Only Cleared games fill slots and finish Assignments.
_Avoid_: Done, beaten, completed (that is the Game Completion itself)

**Finished**:
A Run that reached its Challenge's goal: every slot of a fixed range Cleared, the Pool's target Cleared, or the assigned game Cleared. A member may Finish the same Challenge again in a later Run.
_Avoid_: Completed, won, done

**Expired**:
A Run that was not Finished before its Season or Edition ended. It stays on the member's profile.
_Avoid_: Failed, lapsed, timed out

**Caught Up**:
A Run of a Challenge that gains a slot every year, such as Years Alive, in which every slot up to the current year is Cleared. It stops being Caught Up when the next year's slot opens.
_Avoid_: Finished, complete (for a Run that keeps growing)

**Abandoned**:
A Run its member chose to leave. It stays on the member's profile unless they delete it.
_Avoid_: Failed, quit, cancelled

**Always Open**:
A Challenge members can start a Run of at any time, until its end date if the Host set one.
_Avoid_: Permanent, evergreen, ongoing

**Season**:
The dates, repeating every year, during which a Seasonal Challenge is Open, such as 21 June to 22 September. A Run of a Seasonal Challenge starts and ends within one Season, and only play during it counts.
_Avoid_: Window, period, edition

**Seasonal**:
A Challenge that is Open only during its Season and Closed the rest of the year. Members take part in whichever year they like, and may take part again in later years.
_Avoid_: Yearly, annual, recurring

**Edition**:
One cycle of an Assignment Challenge: members sign up, are drawn into pairs, are assigned a game and then have until the Edition ends to Clear it.
_Avoid_: Round (that is voting), season, instance

**Challenge Format**:
The way a Challenge decides which games count: Slots, Pool or Assignment.
_Avoid_: Type, kind, mode

**Slots**:
The Challenge Format where a Run has one place to fill for each year in a range, such as every year from the member's birth year to now. A game can fill the slot of any year it was released in, anywhere, but only one slot in a Run. A range that ends at the current year gains a slot each new year.
_Avoid_: Checklist, grid

**Pool**:
The Challenge Format where a Run Finishes by Clearing every Core Game plus a number of Optional Games the Host sets (none by default), such as the mainline Final Fantasy games with the spin-offs as Optional Games. A member may keep playing beyond it.
_Avoid_: Series challenge, list

**Core Game**:
A game in a Pool that every Run must Clear to Finish. The Host can add or remove Core Games at any time, such as adding a new mainline entry the day it comes out.
_Avoid_: Required game, main game, mandatory

**Optional Game**:
A game in a Pool that counts toward a Run but is not required. A Run needs as many Optional Games Cleared as the Host sets, and may Clear more.
_Avoid_: Bonus game, extra, side game

**Pool Proposal**:
A member's proposal that a game be added to a Pool Challenge. The Host, or a Moderator or above, accepts it as a Core or Optional Game or declines it.
_Avoid_: Suggestion (that is for the bot or website), nomination (that is for GOTM), pitch

**Assignment**:
The Challenge Format where another member chooses the game a member must play, such as a Secret Santa pick from their backlog.
_Avoid_: Gift, pick (when meaning the format)

## GOTM

**Round**:
One numbered month of club voting, such as round 135. Members nominate games, then vote, and each Category gets a winner. A round is labelled with a month; older rounds use the month of the vote, newer ones the month after it.
_Avoid_: Issue, poll, month (when meaning the round)

**Category**:
One of the two halves of a round: GOTM (Game of the Month, an RPG) and NR-GOTM (Non-RPG Game of the Month). Each Category has its own nominations, vote and winner.
_Avoid_: Track, Award (that is the GOTY Vote)

**Nomination**:
A member putting one game forward in one Category of a round, with an optional reason. A member has at most one Nomination per Category per round. Nominations imported from old Discord posts may have an unknown nominator until someone credits them. Staff can remove a Nomination, giving a reason; a removed Nomination does not appear anywhere.
_Avoid_: Entry (that is the round's winner record), pick, suggestion

**GOTM History**:
Every closed round with its winners. Each round opens to its Round Page.
_Avoid_: Archive, ledger, hall of fame

**Round Page**:
One closed round in full: for each Category, the winner and every other Nomination with who nominated it and why. When the round had a vote, it also shows the vote counts and any runoff. A round that is still taking nominations or votes has no Round Page; it is on the voting page.
_Avoid_: Round detail, nomination history

## GOTY Vote

**GOTY Vote**:
The club's yearly vote on its best games of a year, held once per year and named for it, such as GOTY Vote 2026. It has three Awards. A GOTY Vote exists from 1 January of its own year and is upcoming until its nominations open the following January; meanwhile it shows the Year So Far. In January two GOTY Votes overlap, and the one taking nominations or votes is the Current GOTY Vote.
_Avoid_: GOTY nominations, GOTY round, Year GOTY

**Current GOTY Vote**:
The GOTY Vote members are shown by default: the one taking nominations or votes, or waiting on a runoff or a tie, if there is one; otherwise one decided within the last 30 days, so its results stay up; otherwise the upcoming one.
_Avoid_: Latest GOTY Vote, active year

**Year So Far**:
What an upcoming GOTY Vote shows before nominations open: the year's GOTM and NR-GOTM winners to date, and the games first released that year that members have completed, are playing or have reviewed. These are not nominations, and nothing about them carries into the vote except the GOTM and NR-GOTM winners, which become their Awards' ballots.
_Avoid_: Preview, contenders, shortlist

**Award**:
One of the three titles a GOTY Vote decides: GOTM of the Year, NR-GOTM of the Year and Game of the Year. Each Award has its own ballot and is voted on like a GOTM round, runoff included. An Award with one candidate goes to it without a vote, and an Award with no candidates is not given that year.
_Avoid_: Category (that is GOTM vs NR-GOTM in a round), section, prize

**GOTM of the Year**:
The Award for the best of a year's GOTM winners. Every GOTM winner from the rounds labelled with a month of that year is on the ballot; nobody nominates.
_Avoid_: GOTM GOTY

**NR-GOTM of the Year**:
The Award for the best of a year's NR-GOTM winners. Every NR-GOTM winner from the rounds labelled with a month of that year is on the ballot; nobody nominates.
_Avoid_: NR-GOTM GOTY

**Game of the Year**:
The Award for the best game first released that year. A game is eligible when its earliest release anywhere falls in that year; an Alternate Version counts by its own release, so a remake can be eligible while the original is not. Each member nominates up to three eligible games, whether or not they have played them; a game with no known release cannot be nominated until staff record one. A game can win Game of the Year as well as GOTM or NR-GOTM of the Year.
_Avoid_: Year GOTY, GOTY (when meaning only this Award)

## Club Codex

**Club Codex**:
The Feature that keeps the club's story about itself, in three parts: Club History, Club Lore and Fun Facts.
_Avoid_: Club Lore (when meaning the whole Feature), wiki, archive

**Club History**:
The club's official record of how it got to where it is, told as History Events in date order.
_Avoid_: Timeline (when meaning the record itself), changelog

**History Event**:
A dated moment that changed the club, such as its founding, a member joining or leaving the staff, a move to another platform, or a rule change. Its date can be a year alone, a month and year, or a full date, as precisely as the club remembers it, and it has one History Event Kind. Staff write every History Event by hand; role changes never create one. History Events are factual, only Admins and Superadmins write them, and any of them can edit or remove any History Event.
_Avoid_: Event (unqualified), entry (unqualified)

**History Event Kind**:
One of the fixed sorts of History Event: Founding, Staff, Platform, Rules or Milestone.
_Avoid_: Category, type, tag

**Club Lore**:
The stories the club tells about itself, kept as Lore Entries.
_Avoid_: Legends, tales

**Lore Entry**:
A story about the club, usually funny and several paragraphs long, which may be tied to a date. Regulars and above publish Lore Entries straight away without staff review, and each one credits its author.
_Avoid_: Story, post, anecdote

**Fun Fact**:
One or two standalone sentences about the club or its members, such as a member's original nickname or the origin of an inside joke, which the bot posts for members to read. Regulars and above publish Fun Facts straight away without staff review, and each one credits its author. The bot shows every Fun Fact once before showing any again, and a new Fun Fact jumps the queue.
_Avoid_: Trivia, tidbit, did-you-know

**Daily Fun Fact**:
The bot's post of the next Fun Fact in general chat at 15:00 America/New_York every day. A member can also ask the bot for a Fun Fact at any time; it comes from the same queue, is posted for everyone to see, and never replaces the Daily Fun Fact.
_Avoid_: Fact of the day, daily trivia

The same moment can appear in more than one part of the Club Codex, such as a History Event recording that something happened and a Lore Entry telling the story, and any Club Codex entry can link to any others, the link showing on both. Members named in Club Codex entries are not asked for their consent and have no special say over them. An author can edit or delete their own Lore Entries and Fun Facts, and Moderators and above can edit or remove anyone's. Club History is public; Club Lore and Fun Facts are for Members only.

## Patch Notes

**Patch Notes**:
The place where members read what changed on the club's website and bot: what was added, what improved and which bugs were fixed, written for members rather than developers. It is a Feature that members can hide, and anyone can read it, Visitors included.
_Avoid_: Changelog, news, release notes, updates

**Patch**:
One dated post in the Patch Notes that gathers a batch of changes, sorted into new, improved and fixed. Only Admins and Superadmins write and publish it; until it is published nobody else can see it. Publishing puts it on the website only; staff post it to Discord as a separate step. Patches are numbered in order from 1.
_Avoid_: Release (that is the Release Calendar's term), update, changelog entry, news item

**Pending Change**:
A change merged into the club's website, bot or backend that may go into a coming Patch. Each one comes from one merged pull request, waits until staff either put it in a Patch or dismiss it, and is never shown to members as it is. One line in a Patch can cover several Pending Changes, such as the website, bot and backend parts of a single new feature.
_Avoid_: Commit, PR (when meaning the change members read about), entry

## Roadmap

**Roadmap**:
The members-only page where staff show what is planned for the club's bot and website, as Roadmap Items grouped into Milestones, with the Milestones already Reached kept below as a record of what shipped. Members read it; only Admins and Superadmins edit it. Asking for something belongs on the Feedback Board, not here.
_Avoid_: Feedback Board, changelog, plan, patch notes

**Milestone**:
A named stop on the Roadmap, such as "Launch" or "In The Future", placed in an order staff choose. It may have a target date known to a Date Precision; without one it reads TBA.
_Avoid_: Lane, phase, release, version, sprint

**Reached**:
A Milestone staff have marked as arrived, on the date they did so. Its Roadmap Items are all Shipped by then; anything left unfinished has moved to another Milestone. A Reached Milestone stops being a column and is kept on the Roadmap as a heading over what shipped with it. Staff can take a Milestone back from Reached.
_Avoid_: Done, completed, closed, released

**Roadmap Item**:
One planned change on the Roadmap, written by staff in words members understand, sitting in exactly one Milestone. It may say whether it touches the bot, the website or both, and it may answer one or more pieces of Feedback; a piece of Feedback is answered by at most one Roadmap Item.
_Avoid_: Task, ticket, issue, feature (a Feature is a part staff flag)

**Shipped**:
A Roadmap Item staff have marked as delivered, on the date they did so. It can be Shipped while its Milestone is still to come, and then shows as ready in that Milestone. Staff can take it back.
_Avoid_: Done (that is Feedback's), released, live (that is a Feature Flag state)
