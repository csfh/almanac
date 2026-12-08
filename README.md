# Almanac

A World of Warcraft addon (Interface 16001, the Forever client) that writes a **full snapshot of your character** into
its saved variables every session, so that agents, LLMs and other addons can read it and help you play. A small viewer
in the game shows the newest one.

It needs **Swatch**, which provides the font of the viewer's words.

## When it snapshots

Twice per session:

1. **8 seconds after the world first loads** (login or `/reload`), when quests, bags and spells have finished loading
   (`trigger` = `login` or `reload`).
2. **At `PLAYER_LOGOUT`** (logout, quit or `/reload`), `trigger` = `logout`, when the player is still readable.

The game only writes saved variables at logout or `/reload`, so that snapshot is what the file shows as latest.
A real quit can fire after the client has torn the player down (max health 0); that one is skipped and the session's
last good snapshot stays. While you are playing, the file on disk still shows the previous session. Zoning and
instance loads never take snapshots.
`Almanac.Snapshot()` takes one on demand.

## Where the data is

`WTF/Account/<ACCOUNT>/SavedVariables/Almanac.lua`, written by the game when you log out or `/reload`. It is a Lua file
that assigns one table, `AlmanacDB`. Read it with `tools/almanac.lua` (below) or load it in any Lua.

```
AlmanacDB = {
  schema = 1,
  _readme = "...",                       -- this layout, in one paragraph
  settings = { maxSnapshots = 12 },      -- snapshots kept per character (two per session) (oldest are pruned; the latest never is)
  latest = { id, character, time, utc, localTime },     -- SENTINEL: the newest snapshot of any character
  characters = {
    ["Name-Realm"] = {
      latest = "<snapshot id>",          -- SENTINEL: this character's newest
      order  = { "<oldest id>", ..., "<newest id>" },
      lastSeen = <epoch>,
      snapshots = { ["<id>"] = { ...snapshot... }, ... },
      caches = { bank = {...}, recipes = {...}, played = {...} },   -- things only readable at a window
    },
  },
}
```

**Finding the newest snapshot:** `AlmanacDB.characters[AlmanacDB.latest.character].snapshots[AlmanacDB.latest.id]`.
That snapshot also carries `isLatest = true`; the flag is removed from the previous one.

## A snapshot

```
id         "20261124-153012-9f3a21bc"   sortable UTC date and time, then 8 hex digits unique to this snapshot
schema     1
isLatest   true                         only on the newest
character  "Name-Realm"
trigger    "login" | "reload" | "logout" | "world" | "manual"
session    "<hex>"                      same for every snapshot of one play session
time       epoch seconds
utc        "2026-11-24T15:30:12Z"
localTime  "2026-11-24 10:30:12"        the player's clock
day        "2026-11-24"                 the player's local day
game       { version, build, buildDate, interface, locale, realm, region, addon }
data       { <section> = table, ... }   see below
errors     { <section> = "message" }    only present if a section failed; the rest is still there
carriedForward { "<section>", ... }     only on a logout snapshot: sections that could not read every row, taken whole from the snapshot before
elapsedMs  how long collecting took
```

Money is in **copper**. Item links are the game's raw links (`|Hitem:itemID:enchantID:gem1:...|h[Name]|h`); the item
ID, enchant and gems are also given as plain fields where it matters. A section is **left out** when this client does
not have the API for it, or when the data could not be read (never invented). Values the game hides during combat
restrictions ("secret values") are dropped, not guessed.

## Sections (`snapshot.data.<name>`)

| Section | What it holds |
|---|---|
| `character` | name, guid, class, race, sex, faction, level, money, xp (current, max, rested), guild and rank, hearthstone location, resting, power type, max health and power, honor, current title, **last `/played`**, stats (strength to spirit with buffs), armor, attack power, speeds, crit, dodge, parry, block, haste, resistances, spell power, mana regen, combat ratings (non-zero), PvP kills |
| `equipment` | every worn item and equipped bag: slot, item ID, name, link, quality, item level, enchant ID, gem IDs, durability, broken; average item level |
| `bags` | every bag (and keyring, reagent bag): name, size, free, every item: slot, item ID, name, link, count, quality, bound, lootable, item level (gear) |
| `bank` | what the bank held **the last time its window was open**, with `at` (epoch). Absent if the bank was never opened |
| `quests` | the whole quest log with zone header, level, objectives (have/need), tag, ready-to-turn-in, waypoint, tracked; `completed` (every completed quest ID, sorted), counts, max, watched, super-tracked. `hiddenByCollapse` is set if collapsed zones hid quests that could not be expanded. The logout snapshot never expands headers; a section that finds one collapsed is taken whole from the snapshot before (`carriedForward`), and only when there is none are the quests under it counted in `hiddenByCollapse` |
| `spells` | the spellbook by line (General, class, professions): spell ID, name, rank, type (Spell, FutureSpell, Flyout...), passive, off-spec; pet spells |
| `talents` | active spec, trait-tree config, every purchased node (node, entry, spell ID, name, rank/max), unspent points, saved configs, selected PvP talents |
| `skills` | every skill line (professions, weapons, languages) with rank and max, and the profession list |
| `recipes` | per profession, the recipes known **the last time that profession's window was open**, with `at` |
| `reputation` | every faction: standing, value, floor, ceiling, at war, watched |
| `currencies` | every currency: quantity, max, weekly earned and cap, total earned |
| `achievements` | completed achievements with date, and total points (if the client has them) |
| `titles` | known titles and the current one |
| `auras` | buffs and debuffs now: spell ID, name, stacks, duration, `remaining` seconds, dispel type |
| `world` | zone, subzone, map (ID, name, x, y), instance, saved instances |
| `group` | in group or raid, members (name, class, level, role), friend counts only |
| `actionbars` | every filled action slot (spell, macro, item) |
| `macros` | account and character macros with their full text |
| `bindings` | every key bound to a command |
| `collections` | owned mounts. `pets.owned` counts all owned pet IDs. `pets.list` holds the available details for the first 400 IDs returned by the pet journal. |
| `addons` | installed addons: name, title, loaded, version |

Other addons can add sections: `Almanac.RegisterSection("name", function(caches) return { ... } end)`. A section that
raises an error is recorded in `errors` and never loses the others.

## Reading it

```
lua tools/almanac.lua <path to Almanac.lua> list                       every character and snapshot
lua tools/almanac.lua <path> latest                                     newest snapshot of any character, as JSON
lua tools/almanac.lua <path> latest <Name-Realm>
lua tools/almanac.lua <path> get <Name-Realm> <snapshot id>
lua tools/almanac.lua <path> section <Name-Realm> <section> [id]        e.g. section Grimwes-Doomhammer quests
```

Works with Lua 5.1 to 5.4 and LuaJIT; no libraries needed.

From another addon: `Almanac.GetLatest()` (this character), `Almanac.GetLatest("Name-Realm")`, `Almanac.GetLatest("*")`
(newest overall), `Almanac.GetSnapshot(key, id)`, `Almanac.Characters()`, `Almanac.OnSnapshot(function(snapshot, key) end)`.

## In the game

Almanac has a line in the game's Addon Compartment (the minimap's addon button):

- **click**: Almanac's page in the game's Settings (Options > AddOns > Almanac). There is nothing to set; the page has
  an **Open the viewer** button.
- **right-click**: opens or closes the viewer.

The viewer shows the newest snapshot of the character you are playing: when it was taken and why, how many snapshots
are kept, and a row per section saying how much it holds (a failed section shows its error in red). It reads the
snapshot already in memory, so it shows this session's first snapshot from 8 seconds after the world loads, and
redraws when a new one is taken while it is open. It only reads: it never takes a snapshot or changes one.

It is built from the game's own pieces: the game's portrait window (`PortraitFrameTemplateNoCloseButton`, its
`PortraitFrameTemplate` border, Almanac's icon in the round corner) with the game's floating close button, a
`WowScrollBoxList` with a `MinimalScrollBar`, and the character sheet's header plates (`UI-Character-Info-Title`) and
row stripes (`UI-Character-Info-Line-Bounce2`). Drag it by its title; it remembers where you leave it
(`settings.viewer`). Escape closes it.

A section that could not be read is said once in chat: Almanac's name, then the words.

## Good to know

- The saved file grows with every snapshot; `settings.maxSnapshots` (default 12 per character, i.e. six sessions) prunes the oldest. A real snapshot is a few hundred KB (the completed-quest list, spellbook, bank and addon list are the big parts), and the game parses the whole file at every login, so raise the number with care.
- It contains your macros, your party members' names and your bank and bags: treat the file as private.
- Reading the quest log, reputations and currencies briefly expands collapsed headers and collapses them again. The logout snapshot leaves headers as they are. A quests, reputation or currencies section that finds a collapsed header takes that whole section from the snapshot before it (listed in `carriedForward`), so nothing disappears; if there is no earlier snapshot (`maxSnapshots = 1` prunes it, and a logout within 8 seconds of loading has none), what could be read is kept and quests under the header are counted in `hiddenByCollapse`.
- Not captured: other characters' data that the game does not expose, quest rewards, trade skill materials, the guild
  roster and friend names (counts only).

## Files

`src/Util.lua` (cleaning, ids), `Core.lua` (snapshots, sentinels, pruning, API, triggers), `Sections/*.lua` (one per
area), `Viewer.lua` (the window), `Options.lua` (the page in the game's Settings and the compartment's line),
`tools/almanac.lua` (the reader).

## Install

Put `src/` in the game's `Interface/AddOns/` folder under the name `Almanac` (or run `../link.sh almanac`), with
Swatch beside it, then restart the game.

## Tests

Offline, from the addon root, with `lua5.1 tools/<name>.lua`:

- `test_played.lua` (which snapshot `/played` goes into), `test_actions.lua` (the `actionbars` section),
  `test_bags.lua` (the `bags` collector), `test_character.lua` (the `character` section), `test_equipment.lua` (the
  `equipment` section), `test_group.lua` (the group in `Sections/World.lua`), `test_logout.lua` (the logout
  snapshot), `test_sections.lua` (the sections that read the game's lists), `test_skills.lua` (the professions of the
  `skills` section), `test_talents.lua` (the `talents` section);
- `test_page.lua` (the toc, the page in the game's Settings and the compartment's line) and `test_viewer.lua` (the
  viewer), both on a stub game, `tools/world.lua`.

```
for f in tools/test_*.lua; do lua5.1 "$f" || echo "FAILED $f"; done
luacheck .
```

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Christoffer Hallas.

If you send a pull request or other contribution, you agree to the [CLA](CLA.md).
