# Gearsetter

A World of Warcraft (retail) addon that equips the best gear in your bags for your class, spec and
hero tree, using the stat priorities from class guides. PvE only. It is a general guideline, not a
sim, and it never sells or destroys anything.

**Status: early development.** See [the plan](docs/PLAN.md).

| Command | Does |
|---|---|
| `/gearsetter equip` | Wears the best gear from your bags. Use this as a macro on any character. The Equip button on the character panel does the same |
| `/gearsetter plan` | Opens a window showing what that would change. Right-clicking the Equip button opens it too |
| `/gearsetter stats` | Opens the same window on your stat priorities, where you can reorder them or pick another of the guide's lists |
| `/gearsetter bis` | Opens the same window on a spec's best in slot lists and trinket tiers |
| `/gearsetter blacklist` | Opens the same window on the items to never equip. Drag items in, or right-click one on the Gear tab |
| `/gearsetter credits` | Opens the same window on the guide writers, with links to copy |
| `/gearsetter minimap` | Shows or hides the minimap button. Left-click it to open the window, right-click to equip, drag to move |
| `/gearsetter` | Shows your spec's stat priority |

It asks before equipping anything that would bind, and can't change gear in combat.

Each time it equips, it also saves your gear to the equipment set tied to your spec, so switching sets
never brings back old gear. It makes the set if you have none, and asks once before changing a set you
made yourself. `/gearsetter sets` turns this off or on.

## Development

Link the `Gearsetter` folder into `World of Warcraft/_retail_/Interface/AddOns`, then restart the game.

| Command | Does |
|---|---|
| `python3 tools/build_data.py` | Checks `data/` and regenerates `Gearsetter/Data/` |
| `luacheck Gearsetter tests` | Lints |
| `stylua Gearsetter tests` | Formats |
| `busted` | Runs the tests (Lua 5.1 or LuaJIT) |

Branch from `release` and open pull requests into it.

## Credits

Guide data comes from [Icy Veins](https://www.icy-veins.com/wow/) and its guide writers. Each spec's
file names its writers and links to the guide. The code is [MIT licensed](LICENSE); the guide data
[is not ours and is not covered](NOTICE.md).
