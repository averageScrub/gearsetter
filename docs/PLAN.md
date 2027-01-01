# Gearsetter plan

Status: scoring, equip command, button, and all the GUI pages built, and tried in game. API facts marked [wiki] were read on warcraft.wiki.gg, and
[source] in Blizzard's UI source for 12.1.7.71586 (github.com/Gethe/wow-ui-source), both on
2027-01-01. [confirmed] means seen in the game client, and [test] still needs checking there.

## Goal

One button or one universal macro equips the recommended gear from the player's bags, for any
class, spec and hero tree. PvE only. It gives a guideline, not a sim. The Great Vault is out of scope.

Main audience: levelling characters and fresh max-level characters who want to equip upgrades
quickly. The addon only swaps gear. It never sells, destroys or flags items to vendor; that is
always the player's job.

## Target

Retail only. No Classic version of any kind is planned.

Retail 12.1.7, `## Interface: 120107` [wiki]. 12.2.0 (`120200`) is on PTR.

## Where the UI can go

| Surface | Use | Notes |
|---|---|---|
| Button on the character panel | Main "equip" button | Right of the weapon slots, centred in the strip along the bottom: `CENTER` at 62, -14 from the off hand slot's `RIGHT` [confirmed] |
| Addon compartment (minimap dropdown) | Open the GUI | Declared in the TOC with `AddonCompartmentFunc` [wiki] |
| Standalone movable window | Main GUI | Full layout control |
| Settings > AddOns | Entry that opens the GUI | `Settings.RegisterCanvasLayoutCategory` + `RegisterAddOnCategory` [wiki] |
| Slash command | `/gearsetter equip`, `/gearsetter` | `/gearsetter equip` is the universal macro |
| Item tooltips, bag overlays | Later, optional | Bag addons vary, so not in v1 |

Recommendation for v1: character panel button, compartment entry, standalone window, slash command.

The window (`UI/Window.lua`) has one tab per page.

Gear page (`UI/GearPage.lua`): one row per change, worn item on the left (blank if the slot is empty)
and its replacement on the right, with tooltips on mouseover. Its Equip button also asks again about binds the player turned down.

Stats page (`UI/StatsPage.lua`): opens on the player's spec and the list in use. Any spec can be viewed
and edited. Arrows reorder the four secondary stats; an edited order drops the guide's ties and
thresholds (shown beside each stat), and returning to the guide's order restores them. Hero tree lists follow the player's
talents unless they pick another list, such as Mythic+. Scoring uses whatever is chosen here.

Minimap button (`UI/MinimapButton.lua`): left-click opens the window, right-click equips, drag to move,
`/gearsetter minimap` to hide. The same clicks work from the game's addon menu. Written by hand for a
round minimap, so no library is bundled.

For the design pass: split class and spec into two menus, so a player's other specs are one click away.

Blacklist page (`UI/BlacklistPage.lua`): drag an item in, or right-click a replacement on the Gear page.
Kept for the whole account and by item ID, so every version of the item counts. Gear already worn
is left alone.

Best in Slot page (`UI/BisPage.lua`): a spec's lists and trinket tiers, with sources and a tick on items
the player has. For looking only.

Credits page (`UI/CreditsPage.lua`): every spec's writers, with guide links in a box to copy from.

New files need a full game restart. Edits to existing ones only need `/reload`.

## Equip flow

1. Refuse in combat and say why. Do not queue silently.
2. Detect spec and hero tree. `C_ClassTalents.GetActiveHeroTalentSpec()` returns a SubTreeID or
   nil [wiki]. On nil (low level), fall back to the spec's default priority. Void-Scarred is
   126, which the wiki does not list [confirmed].
3. Collect equipped items and bags 0-4. Banks are excluded.
4. Drop blacklisted items and anything the character cannot equip.
5. Score the candidates and choose the best legal set.
6. Split out items that would bind. `isBound` from `GetContainerItemInfo` is not enough:
   warbound-until-equipped items report `isBound = true` [confirmed]. Use `Equip.WouldBind`.
7. Equip the already-bound items, then ask about binding ones one at a time through the game's own
   popup. Never auto-accept a bind. A declined item is not asked about again
   until /reload, unless the player equips from the Gear page.
8. Report what changed, what was skipped and why.

`C_Item.EquipItemByName(itemInfo, dstSlot)` is the equip call; the global version was removed in
12.1.5 [wiki]. The game fires `EQUIP_BIND_CONFIRM(slot, itemLocation)` for BoE items [wiki].
Two sibling events cover items that are still refundable or tradeable:
`EQUIP_BIND_REFUNDABLE_CONFIRM` and `EQUIP_BIND_TRADEABLE_CONFIRM` [source]. Blizzard's own popup
answers all three with `EquipPendingItem(slot)` or `CancelPendingEquip(slot)` [source].
Warbound-until-equipped items are found with `C_Item.IsBoundToAccountUntilEquip(itemLocation)`
[source] and need the same confirmation.
Out of combat, no key press or click is needed [confirmed]. In combat the game blocks addons from
calling `EquipCursorItem` and shows the player an error [confirmed], so check first. Equip by bag position (pickup, then `EquipCursorItem(slot)`), which works [confirmed]
and tells apart two copies of one item.

The slot in the bind events is an index for the pending equip (0 when tested on gloves), not an
inventory slot [confirmed]. Blizzard's popup does not name the item, and Cancel leaves it on the
cursor [confirmed]. `Equip.lua` names it in chat and a tooltip, and puts it back on Cancel [confirmed].

### Equipment sets

After a run finishes, `Equip.SaveSet` saves the worn gear to the equipment set tied to the spec
[confirmed]. Without one it uses a set named after the spec, or makes it with the main hand's icon,
leaving out shirt and tabard. A set the player made is only changed after they agree once, and keeps
its icon and ignored slots. `CreateEquipmentSet` saves ignored slots as empty, so equipping the set
would take those items off; saving again straight away records them as ignored [confirmed]. A run
stopped by combat saves nothing; one that finishes as a fight starts saves after it. Choices are
kept per character by set name. `/gearsetter sets` turns it off. `C_EquipmentSet` calls follow
Blizzard's equipment manager [source].

## Choosing gear

`C_Item.GetItemStats(link)` gives stats per item, with the primary stat already matched to the
current spec on items that adapt [confirmed]. It leaves out gems and enchants
[confirmed], so an enchanted old item is not favoured. Sockets show as `EMPTY_SOCKET_PRISMATIC`,
filled or not [confirmed].

Score = sum of stat amount x weight. Guides give an order, not weights, so weights are a house rule:
primary stat 1, best secondary 0.6, then down 0.05 per rank (half that for `>=`). For Strength and
Agility specs, weapon damage also counts. Call the numbers approximate wherever they are shown.

What the 40 guides agree on, and the scoring must reproduce:

- Item level (through primary stat) usually beats better secondaries.
- Rings and necks have no primary stat, so there secondaries can beat item level.
- Secondaries are close in value, so weight steps should be small.
- Every guide lists the same diminishing returns ratings (in `data/curated.json`).

Some guides have several lists. The universal macro uses the one marked `default`; the GUI lets the
player pick another. Defaults are house choices: raid for healers, defensive for tanks, single
target for Feral, and the Mythic+ list for Beast Mastery because its guide prefers it for all-round play.

Rules, all in `Core/` with their numbers at the top of each file:

- The whole set is chosen together, which finds the true best under every limit.
- Rings: the best pair, respecting unique-equipped.
- Weapons: whole setups are compared, using each spec's allowed setups in `Core/Weapons.lua`. At
  equal item level a two-hander and a pair count as even. An unsuitable setup is only used when
  there is nothing else.
- Tier sets: a 2-piece bonus is worth 12.5 item levels on each of its 2 slots, and a 4-piece 17.5 on
  each of its 4. That covers active bonuses, and at max level the spec's current tier set. Ending a bonus is always announced.
- Crafted embellishments and other limited categories: respect the limit.
- Armour type: another type than the class's own counts for 60%, since it loses the 5% bonus.
- Trinkets while levelling: take the higher item level.
- Trinkets at max level: leave alone unless a slot is empty or the lead is 20 item levels. A
  trinket in the guide's tiers is never replaced by an unlisted or lower-tier one. Better-ranked
  trinkets that do not meet the lead are only suggested.
- Trinkets made for other specs, or with only stamina (except for tanks), are skipped.
- Shirt and tabard: never touched.
- Small gains: a change must beat the worn item by 2%.

Not handled yet: diminishing returns, thresholds such as "Haste until 25%" (the stat keeps its first
place), Shadow Priest's rating ranges, and the value of sockets.

## Guide data

One JSON file per spec in `data/specs/`, generated into Lua for the addon. Each file holds:

- class, spec, role, and hero trees with SubTreeIDs
- stat priorities in order, tagged with hero tree, content (raid, Mythic+) or goal (defensive,
  damage) where the guide splits them, plus thresholds such as "Haste until 25%"
- stat targets: rating ranges, currently only Shadow Priest
- short paraphrased notes
- BiS lists (Overall, Mythic+, Raid; per hero tree for Discipline): slot, item ID, name, source
- trinket tiers. If a guide lists a trinket twice (Seed of Radiant Hope, Holy Paladin), use the
  higher tier
- attribution: author(s), guide title, URL, guide patch, guide updated date, date retrieved

Guide prose is not copied. Every spec has visible credit and a link in the Credits page. WoW cannot
open a browser, so links appear in a copyable text box.

User edits live in SavedVariables as overrides, so data updates never overwrite them.

### Acquisition

40 specs, 80 pages. Icy Veins blocks automated clients, so pages are saved by hand from a browser
into `scraped/` (git-ignored) and parsed locally with `python3 tools/parse_guides.py`. Its FAQ
permits copying guides with credit and a visible link. All 80 pages for 12.1.7 parsed on
2027-01-01. To refresh for a new patch, save the pages again and rerun the parser.

The parser takes stat order (including `>` versus `>=`), BiS item IDs, bonus IDs, catalyst source
items, trinket tiers and attribution. Hero trees, list contexts and paraphrased notes are hand
written in `data/curated.json`, checked against the guides and merged in. Review that file on
every refresh, since the parser cannot tell when a note has gone stale.

## Repo

```
Gearsetter/        addon: TOC, Core/ (pure logic), UI/, Data/ (generated)
data/specs/        JSON source of truth
tools/             parser, validator, Lua generator
tests/             busted specs and item fixtures
docs/
```

Keep scoring and set selection free of WoW API calls so they can be tested outside the game.

`.gitignore`: `scraped/`, `.release/`, `*.zip`, `.env`, `__pycache__/`, `.venv/`, `luacov.*`,
editor and OS files, `.claude/settings.local.json`. Commit the generated Lua, and have CI check
that it matches the JSON.

Tests:

- busted: scoring, ties, ring pairs, weapon setups, set bonuses, blacklist, BoE split
- data: schema, all 40 specs and their hero trees present, every spec has author and URL
- in game: a manual checklist, since the real client cannot run in CI

CI on every PR: luacheck, StyLua check, busted, data validation, generated-file check.

Release on tag: `BigWigsMods/packager@v2` with `fetch-depth: 0` [wiki]. It can publish to
CurseForge, Wago, WoWInterface and GitHub Releases. Needs API tokens as repo secrets.

Branches: feature branches PR into `release`, with CI required. Tag from `release`.

## Order of work

1. Guide data, committed to `main`
2. Repo scaffolding and CI
3. Throwaway in-game probe for every [test] item (done)
4. Scoring core with tests
5. Equip flow, macro and BoE confirmation
6. UI design, then the GUI
