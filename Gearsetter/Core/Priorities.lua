-- Which stat list is in use, and the player's own changes to it. No WoW API calls.
-- saved is the player's data for one spec:
--   list     key of the list they picked, or nil to use the guide's default for their hero tree
--   orders   their own stat order for a list, by key
local _, ns = ...

local Priorities = {}
ns.Priorities = Priorities

local SECONDARY = { ["Critical Strike"] = true, Haste = true, Mastery = true, Versatility = true }

-- Stable when the guide data is updated. Guides never split one spec's lists in two ways at once.
function Priorities.Key(entry)
    return entry.heroTree or entry.content or entry.goal or "all"
end

-- The list the player picked, or nil if they have not, or if the guide no longer has it.
function Priorities.Picked(spec, saved)
    for _, entry in ipairs(spec.statPriorities) do
        if Priorities.Key(entry) == saved.list then
            return entry
        end
    end
end

function Priorities.Active(spec, subTreeID, saved)
    return Priorities.Picked(spec, saved) or ns.Guide.DefaultPriority(spec, subTreeID)
end

-- Picking a default list means going back to the guide's choice, so that lists made for a hero
-- tree keep following the player's talents.
function Priorities.Pick(entry, saved)
    saved.list = not entry.default and Priorities.Key(entry) or nil
end

-- Secondary stats in the guide's order. A stat listed twice keeps its first place, as in Score.
local function guideOrder(entry)
    local order, seen = {}, {}
    for _, step in ipairs(entry.priority) do
        if SECONDARY[step.stat] and not seen[step.stat] then
            seen[step.stat] = true
            order[#order + 1] = step.stat
        end
    end
    return order
end

-- Secondary stats, best first, and whether the player changed the order.
function Priorities.Order(entry, saved)
    local own = saved.orders and saved.orders[Priorities.Key(entry)]
    return own or guideOrder(entry), own ~= nil
end

-- What the guide adds about each stat beyond its place, by stat: "until 22%", or a tie with the
-- next one. Empty once the player has their own order, where neither applies.
function Priorities.Remarks(entry, saved)
    local remarks = {}
    if select(2, Priorities.Order(entry, saved)) then
        return remarks
    end
    for i = #entry.priority, 1, -1 do -- backwards, so a repeated stat ends on its first place
        local step, following = entry.priority[i], entry.priority[i + 1]
        remarks[step.stat] = step.next == ">=" and (">= %s (about equal)"):format(following.stat)
            or ns.Guide.FormatLimit(step)
    end
    return remarks
end

-- The list in the same form as the guide data, for scoring and printing.
function Priorities.Steps(entry, saved)
    local order, changed = Priorities.Order(entry, saved)
    if not changed then
        return entry.priority
    end
    local steps = {}
    for i, stat in ipairs(order) do
        steps[i] = { stat = stat, next = i < #order and ">" or nil }
    end
    return steps
end

function Priorities.Reset(entry, saved)
    if saved.orders then
        saved.orders[Priorities.Key(entry)] = nil
    end
end

-- Moves the stat at one position to another. Ending up back at the guide's order counts as a
-- reset, which also brings back its ties.
function Priorities.Move(entry, saved, from, to)
    local order, guide = { unpack((Priorities.Order(entry, saved))) }, guideOrder(entry)
    table.insert(order, to, table.remove(order, from))
    if table.concat(order, ",") == table.concat(guide, ",") then
        Priorities.Reset(entry, saved)
    else
        saved.orders = saved.orders or {}
        saved.orders[Priorities.Key(entry)] = order
    end
end
