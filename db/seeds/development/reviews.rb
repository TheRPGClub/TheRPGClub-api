# frozen_string_literal: true

# About sixty Reviews of games the members finished (shelves.rb), so /reviews,
# the Review Feed and /reviews/:id all have something to show. The prose is
# made up and generic; the games are real. The mix covers every state:
# written and score-only takes, RPG and General scorecards, Drafts,
# Published Revisions (one or two), and a Draft Revision on a Published
# Review.
#
# The Review Feed shows only Published takes, so most are Published.
puts "Seeding reviews..."

OPENERS = [
  "I went into %s expecting very little and came out a fan.",
  "%s took me far longer than I planned, and I don't regret an hour of it.",
  "Finally crossed %s off the backlog after years of meaning to.",
  "%s is the kind of game the club exists for.",
  "Played %s on the strength of a nomination thread and I'm glad I did.",
  "I bounced off %s once before. This time it clicked."
].freeze
MIDDLES = [
  "The cast grows on you slowly, and by the last act I cared about all of them.",
  "Combat starts simple and keeps adding just enough to stay interesting.",
  "The soundtrack carried some of the slower stretches.",
  "Pacing sags in the middle, but the back half more than makes up for it.",
  "Exploring the world was the highlight; every corner had something tucked away.",
  "Some of the side content is filler, so pick and choose.",
  "It looks dated in places but the art direction holds up.",
  "The difficulty curve has a couple of spikes that sent me off to grind."
].freeze
CLOSERS = [
  "Easy recommendation for anyone in the mood for something long.",
  "Not perfect, but it stuck with me.",
  "Would happily see it as a GOTM pick.",
  "Go in blind if you can.",
  "I'll be thinking about the ending for a while."
].freeze
REVISIT = [
  "Second playthrough, and it holds up better than I remembered.",
  "Replayed it on a harder setting. Knocking the score down a little; the grind shows the second time.",
  "Came back after the club discussion and noticed a lot more of the foreshadowing."
].freeze
TITLES = [ "A slow burn worth it", "Better than I remembered", "Flawed but lovable", "Comfort food",
           "Not for everyone", nil, nil, nil ].freeze
RPG_FACETS = %w[story characters combat world music visuals pacing].freeze
GENERAL_FACETS = %w[gameplay story music visuals replayability].freeze

paragraph = ->(text) { { "type" => "p", "children" => [ { "text" => text } ] } }
body_for = lambda do |game, rng|
  [
    paragraph.call(format(OPENERS.sample(random: rng), game.title)),
    paragraph.call(MIDDLES.sample(2, random: rng).join(" ")),
    paragraph.call(CLOSERS.sample(random: rng))
  ]
end
facets_for = lambda do |game, rating, rng|
  keys = game.genres.any? { |genre| genre.name == DevSeed::RPG_GENRE } ? RPG_FACETS : GENERAL_FACETS
  { "template" => keys.equal?(RPG_FACETS) ? "rpg" : "general", "order" => keys,
    "scores" => keys.to_h { |key| [ key, (rating + rng.rand(-12..8)).clamp(0, 100) ] } }
end
save = ->(record) { record.save! if record.changed? }

index = 0
DevSeed.members.each_value do |user|
  rng = DevSeed.rng("reviews:#{user.username}")
  completions = UserGameCompletion.where(user_id: user.user_id).includes(game: :genres).order(:gamedb_game_id).to_a
  count = %w[dev_admin party_member].include?(user.username) ? 8 : rng.rand(1..3)

  completions.sample(count, random: rng).each do |completion|
    game = completion.game
    rating = rng.rand(55..97)
    draft = (index % 9) == 4
    quick = (index % 5) == 3
    published_at = [ completion.completed_at + rng.rand(1..20).days, 1.day.ago ].min unless draft

    review = UserGameReview.find_or_initialize_by(user_id: user.user_id, gamedb_game_id: game.game_id)
    review.assign_attributes(
      rating: draft && index.even? ? nil : rating,
      title: quick ? nil : TITLES.sample(random: rng),
      body: quick ? nil : body_for.call(game, rng),
      facets: (index % 3).zero? ? facets_for.call(game, rating, rng) : nil,
      published_at: published_at,
      created_at: published_at || completion.completed_at
    )
    save.call(review)

    unless draft
      revisits = if (index % 11) == 5 then 2
      elsif (index % 7) == 2 then 1
      else 0
      end
      # Matched by position, not date: the dates move with the day the seed runs.
      existing = review.revisions.published.order(:published_at, :revision_id).to_a
      revisits.times do |step|
        at = [ published_at + ((step + 1) * rng.rand(60..200)).days, (2 - step).days.ago ].min
        revision = existing[step] || review.revisions.new
        revision.assign_attributes(rating: (rating + rng.rand(-10..8)).clamp(0, 100),
          body: [ paragraph.call(REVISIT.sample(random: rng)) ], published_at: at, created_at: at)
        save.call(revision)
      end

      if (index % 13) == 6
        revision = UserGameReviewRevision.find_or_initialize_by(review_id: review.review_id, published_at: nil)
        revision.assign_attributes(rating: (rating - 5).clamp(0, 100),
          body: [ paragraph.call("Halfway through a replay; notes so far.") ])
        save.call(revision)
      end
    end

    index += 1
  end
end

seeded = UserGameReview.where(user_id: DevSeed.members.values.map(&:user_id))
puts "  #{seeded.published.count} published, #{seeded.drafts.count} draft reviews; " \
     "#{UserGameReviewRevision.where(review_id: seeded.select(:review_id)).published.count} published, " \
     "#{UserGameReviewRevision.where(review_id: seeded.select(:review_id)).drafts.count} draft revisions"
