# frozen_string_literal: true

# A club-sized fake cast across every role tier. Accounts take the
# 1000000000000000xx id block (DevSeed::USER_ID_PATTERN). dev_admin is the
# account to log in as for staff screens; party_member for a plain member.
puts "Seeding members..."

rng = DevSeed.rng("members")

[
  { username: "dev_admin",      global_name: "Dev Admin",      role_admin: true, role_moderator: true, role_dev: true },
  { username: "party_member",   global_name: "Party Member",   role_regular: true },
  { username: "tavern_keeper",  global_name: "Tavern Keeper",  role_moderator: true },
  { username: "dice_goblin",    global_name: "Dice Goblin",    role_regular: true },
  { username: "loot_hoarder",   global_name: "Loot Hoarder" },
  { username: "crit_fisher",    global_name: "Crit Fisher",    role_regular: true },
  { username: "save_scummer",   global_name: "Save Scummer" },
  { username: "lore_reader",    global_name: "Lore Reader",    role_regular: true },
  { username: "speedrunner",    global_name: "Speedrunner" },
  { username: "backlog_slayer", global_name: "Backlog Slayer", role_newcomer: true },
  { username: "couch_coop",     global_name: "Couch Co-op" },
  { username: "night_owl",      global_name: "Night Owl",      role_regular: true },
  { username: "mana_potion",    global_name: "Mana Potion",    role_moderator: true },
  { username: "grind_enjoyer",  global_name: "Grind Enjoyer",  role_regular: true },
  { username: "side_quester",   global_name: "Side Quester",   role_regular: true },
  { username: "chocobo_rider",  global_name: "Chocobo Rider" },
  { username: "turn_based",     global_name: "Turn Based",     role_regular: true },
  { username: "jrpg_janet",     global_name: "JRPG Janet" },
  { username: "crpg_carl",      global_name: "CRPG Carl",      role_regular: true },
  { username: "random_encounter", global_name: "Random Encounter", role_newcomer: true },
  { username: "fast_travel",    global_name: "Fast Travel" },
  { username: "inn_sleeper",    global_name: "Inn Sleeper",    role_newcomer: true },
  { username: "boss_rusher",    global_name: "Boss Rusher" },
  { username: "map_completer",  global_name: "Map Completer",  role_regular: true }
].each_with_index do |attributes, index|
  user = RpgClubUser.find_or_initialize_by(user_id: format("1000000000000000%02d", index + 1))
  # Most members share a birthday so /birthdays and the dashboard panel fill;
  # every fourth keeps theirs private and every seventh never gave one.
  birth = if (index % 7) != 6
    { birth_month: rng.rand(1..12), birth_day: rng.rand(1..28), birth_year: index.even? ? rng.rand(1980..2004) : nil,
      birthday_shared: (index % 4) != 3 }
  else
    { birth_month: nil, birth_day: nil, birth_year: nil, birthday_shared: false }
  end
  user.update!(
    attributes.merge(birth).merge(
      role_member: true,
      server_joined_at: (60 - (index * 2)).months.ago,
      last_seen_at: rng.rand(0..72).hours.ago,
      message_count: rng.rand(50..12_000)
    )
  )
end

DevSeed.reset!
puts "  #{DevSeed.members.size} members"
