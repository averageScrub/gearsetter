-- Looks things up in the guide data. No WoW API calls, so it can be tested outside the game.
local _, ns = ...

local Guide = {}
ns.Guide = Guide

-- The hero tree with this SubTreeID, or nil if the spec has no such tree.
function Guide.FindHeroTree(spec, subTreeID)
    for _, tree in ipairs(spec.heroTrees) do
        if subTreeID and tree.subTreeID == subTreeID then
            return tree
        end
    end
end

-- The stat list to use when the player has not picked one. Without a known hero tree
-- (low level, or an unrecognised ID) this is the spec's first default list.
function Guide.DefaultPriority(spec, subTreeID)
    local tree = Guide.FindHeroTree(spec, subTreeID)
    local fallback
    for _, entry in ipairs(spec.statPriorities) do
        if entry.default then
            if not entry.heroTree or (tree and entry.heroTree == tree.name) then
                return entry
            end
            fallback = fallback or entry
        end
    end
    return fallback
end

-- "Haste (until 25%) > Mastery >= Versatility"
function Guide.FormatPriority(entry)
    local parts = {}
    for _, step in ipairs(entry.priority) do
        local limit = step["until"]
        local suffix = limit
            and (" (until %d%s)"):format(limit.value, limit.unit == "percent" and "%" or " rating")
        parts[#parts + 1] = step.stat .. (suffix or "")
        parts[#parts + 1] = step.next
    end
    return table.concat(parts, " ")
end
