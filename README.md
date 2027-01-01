# Gearsetter

A World of Warcraft (retail) addon that equips the best gear in your bags for your class, spec and
hero tree, using the stat priorities from class guides. PvE only. It is a general guideline, not a
sim, and it never sells or destroys anything.

**Status: early development.** It can't equip gear yet. `/gearsetter` shows your spec's stat priority.
See [the plan](docs/PLAN.md).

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
