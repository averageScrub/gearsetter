-- Chooses the best set of gear from everything worn and carried. No WoW API calls.
--
-- Items are tables: link, itemID, itemLevel, equipLoc, subclassID, stats, and optionally
--   worn        the slot it is in, if equipped
--   binds       equipping it would bind it
--   offType     armour of a type other than the class's own
--   setID       item set
--   unique      unique-equipped
--   limit       { key, count } for "unique-equipped: thing (2)" categories
local _, ns = ...

local Optimize = {}
ns.Optimize = Optimize

-- A change must beat the worn item by this much, so small gains do not cause constant swapping.
local KEEP_WORN = 1.02
-- A set bonus is worth wearing each piece of it this many item levels lower.
local TWO_PIECE_LEVELS, FOUR_PIECE_LEVELS = 12.5, 17.5
-- How much an item's score grows per item level. Measured on the same items at two item levels.
local GROWTH_PER_LEVEL = 0.0072
local TIER_SLOTS = { 1, 3, 5, 7, 10 }
-- Wearing another armour type loses 5% primary stat overall, which is about half of one slot.
local OFF_TYPE = 0.6
-- At max level a trinket must lead by this many item levels to be an obvious upgrade.
local TRINKET_LEAD = 20
-- When no weapon setup suits the spec, anything wieldable is still better than nothing.
local WRONG_SETUP = 0.1

local RING, TRINKET, MAIN, OFF = { 11, 12 }, { 13, 14 }, 16, 17
local SINGLE = {
    INVTYPE_HEAD = 1,
    INVTYPE_NECK = 2,
    INVTYPE_SHOULDER = 3,
    INVTYPE_CHEST = 5,
    INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7,
    INVTYPE_FEET = 8,
    INVTYPE_WRIST = 9,
    INVTYPE_HAND = 10,
    INVTYPE_CLOAK = 15,
}

local function clash(a, b)
    return a.itemID == b.itemID and (a.unique or b.unique)
end

local function baseScore(item, context)
    local score = ns.Score.Item(item, context.weights)
    return item.offType and score * OFF_TYPE or score
end

-- How many set bonuses this many pieces give.
local function bonuses(count)
    return count >= 4 and 2 or count >= 2 and 1 or 0
end

-- The score each number of bonuses adds, based on the gear worn in tier slots.
local function setValues(worn, context)
    local total, count = 0, 0
    for _, slot in ipairs(TIER_SLOTS) do
        if worn[slot] then
            total, count = total + baseScore(worn[slot], context), count + 1
        end
    end
    local perLevel = count > 0 and total / count * GROWTH_PER_LEVEL or 0
    return { [0] = 0, 2 * TWO_PIECE_LEVELS * perLevel, 4 * FOUR_PIECE_LEVELS * perLevel }
end

-- An option is one way to fill a group of slots: { score, [slot] = item }.
local function bonus(item, slot)
    return item.worn == slot and KEEP_WORN or 1
end

local function singleGroups(items, context, groups)
    local bySlot = {}
    for _, item in ipairs(items) do
        local slot = SINGLE[item.equipLoc]
        if slot then
            bySlot[slot] = bySlot[slot] or {}
            table.insert(
                bySlot[slot],
                { score = baseScore(item, context) * bonus(item, slot), [slot] = item }
            )
        end
    end
    for _, options in pairs(bySlot) do
        groups[#groups + 1] = options
    end
end

-- Puts a pair of rings into slots, leaving worn ones where they are. A new ring goes over one it
-- cannot be worn beside.
local function placeRings(a, b, worn)
    if a.worn == RING[2] or (b and b.worn == RING[1]) then
        a, b = b, a
    elseif not a.worn and not (b and b.worn) then
        local first, second = worn[RING[1]], worn[RING[2]]
        if (second and clash(a, second)) or (b and first and clash(b, first)) then
            a, b = b, a
        end
    end
    return a, b
end

local function ringGroup(items, context, groups)
    local rings = {}
    for _, item in ipairs(items) do
        if item.equipLoc == "INVTYPE_FINGER" then
            rings[#rings + 1] = item
        end
    end
    local options = {}
    for i, a in ipairs(rings) do
        for j = i + 1, #rings do
            if not clash(a, rings[j]) then
                local first, second = placeRings(a, rings[j], context.worn)
                options[#options + 1] = {
                    score = baseScore(first, context) * bonus(first, RING[1])
                        + baseScore(second, context) * bonus(second, RING[2]),
                    [RING[1]] = first,
                    [RING[2]] = second,
                }
            end
        end
    end
    if #options == 0 and rings[1] then
        local slot = rings[1].worn or RING[1]
        options[1] = { score = 0, [slot] = rings[1] }
    end
    groups[#groups + 1] = options[1] and options or nil
end

local function weaponGroup(items, context, groups)
    local mains, offs, options = {}, {}, {}
    for _, item in ipairs(items) do
        local kind = ns.Weapons.Kind(item)
        if kind then
            -- Worn weapons stay in their own hand.
            if item.worn ~= OFF and kind ~= "off" and kind ~= "shield" and kind ~= "holdable" then
                mains[#mains + 1] = item
            end
            if item.worn ~= MAIN and kind ~= "main" and kind ~= "ranged" then
                offs[#offs + 1] = item
            end
        end
    end
    local function add(main, off)
        local proper, mainShare, offShare = ns.Weapons.Judge(context.specID, main, off)
        local score = (baseScore(main, context) + ns.Score.WeaponDamage(main, context.primary, mainShare))
            * bonus(main, MAIN)
        if off then
            score = score
                + (baseScore(off, context) + ns.Score.WeaponDamage(off, context.primary, offShare))
                    * bonus(off, OFF)
        end
        options[#options + 1] =
            { score = proper and score or score * WRONG_SETUP, [MAIN] = main, [OFF] = off }
    end
    for _, main in ipairs(mains) do
        add(main)
        for _, off in ipairs(offs) do
            if main ~= off and not clash(main, off) and ns.Weapons.CanPair(context.specID, main, off) then
                add(main, off)
            end
        end
    end
    groups[#groups + 1] = options[1] and options or nil
end

-- Counts kept while combining groups: pieces of each set that matters, and limited categories.
local function tally(option, counts, context)
    local result = {}
    for key, count in pairs(counts) do
        result[key] = count
    end
    for slot, item in pairs(option) do
        if slot ~= "score" then
            if context.sets[item.setID] then
                local key = "set" .. item.setID
                result[key] = math.min((result[key] or 0) + 1, 4)
            end
            if item.limit then
                local key = "limit" .. item.limit.key
                result[key] = (result[key] or 0) + 1
                if result[key] > item.limit.count then
                    return nil
                end
            end
        end
    end
    return result
end

local function stateKey(counts)
    local parts = {}
    for key, count in pairs(counts) do
        parts[#parts + 1] = key .. "=" .. count
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

-- Adds one group at a time, keeping only the best result for each combination of counts. That
-- finds the true best set without trying every combination.
local function combine(groups, context)
    local states = { [""] = { score = 0, counts = {}, picks = {} } }
    for _, options in ipairs(groups) do
        local nextStates = {}
        for _, state in pairs(states) do
            for _, option in ipairs(options) do
                local counts = tally(option, state.counts, context)
                if counts then
                    local key, score = stateKey(counts), state.score + option.score
                    if not nextStates[key] or score > nextStates[key].score then
                        nextStates[key] =
                            { score = score, counts = counts, option = option, previous = state }
                    end
                end
            end
        end
        -- Nothing fits only if limits already rule out every option, so leave the group as it is.
        states = next(nextStates) and nextStates or states
    end

    local best
    for _, state in pairs(states) do
        for key, count in pairs(state.counts) do
            if key:find("^set") then
                state.score = state.score + context.setValues[bonuses(count)]
            end
        end
        if not best or state.score > best.score then
            best = state
        end
    end
    local chosen = {}
    while best and best.option do
        for slot, item in pairs(best.option) do
            if slot ~= "score" then
                chosen[slot] = item
            end
        end
        best = best.previous
    end
    return chosen
end

-- Sets worth keeping or completing: any with an active bonus, and the spec's current tier set.
local function valuedSets(items, worn, context)
    local sets, counts = {}, {}
    for _, item in pairs(worn) do
        if item.setID then
            counts[item.setID] = (counts[item.setID] or 0) + 1
            sets[item.setID] = counts[item.setID] >= 2 or nil
        end
    end
    if context.maxLevel then
        for _, item in ipairs(items) do
            if item.setID and context.bestInSlot[item.itemID] then
                sets[item.setID] = true
            end
        end
    end
    return sets, counts
end

-- Trinket effects cannot be scored, so these follow simple rules instead. See docs/PLAN.md.
local function trinkets(items, context, chosen, suggestions)
    local carried = {}
    for _, item in ipairs(items) do
        if item.equipLoc == "INVTYPE_TRINKET" then
            if item.worn then
                chosen[item.worn] = item
            elseif
                context.trinketRank[item.itemID]
                or ns.Score.Stats(item.stats, context.weights) > 0
                or (context.tank and (item.stats.ITEM_MOD_STAMINA_SHORT or 0) > 0)
            then
                carried[#carried + 1] = item
            end
        end
    end
    table.sort(carried, function(a, b)
        if a.itemLevel ~= b.itemLevel then
            return a.itemLevel > b.itemLevel
        end
        return (context.trinketRank[a.itemID] or 99) < (context.trinketRank[b.itemID] or 99)
    end)

    local lead = context.maxLevel and TRINKET_LEAD or 1
    for _, item in ipairs(carried) do
        local target
        for index, slot in ipairs(TRINKET) do
            local current, other = chosen[slot], chosen[TRINKET[3 - index]]
            local fits = not (other and clash(item, other))
            if fits and not current then
                target = slot
                break
            elseif fits and item.itemLevel - current.itemLevel >= lead then
                local rank, currentRank =
                    context.trinketRank[item.itemID], context.trinketRank[current.itemID]
                local worse = currentRank and (not rank or rank > currentRank)
                local lowest = not target or current.itemLevel < chosen[target].itemLevel
                if lowest and not (context.maxLevel and worse) then
                    target = slot
                end
            end
        end
        if target then
            chosen[target] = item
        end
    end

    if not context.maxLevel then
        return
    end
    for _, item in ipairs(carried) do
        local rank = context.trinketRank[item.itemID]
        for index, slot in ipairs(TRINKET) do
            local current, other = chosen[slot], chosen[TRINKET[3 - index]]
            if
                rank
                and current
                and item ~= current
                and item ~= other
                and item.itemLevel >= current.itemLevel
                and rank < (context.trinketRank[current.itemID] or 99)
                and not (other and clash(item, other))
            then
                suggestions[#suggestions + 1] = { item = item, old = current }
                break
            end
        end
    end
end

-- Why an item was picked when that is not obvious from its item level, or nil.
local function reasonFor(item, old, counts, wornCounts, context)
    if not old then
        return nil
    end
    local weaker = baseScore(item, context) < baseScore(old, context)
    local setBonuses = item.setID and context.sets[item.setID] and bonuses(counts[item.setID]) or 0
    if weaker and setBonuses > 0 then
        return setBonuses > bonuses(wornCounts[item.setID] or 0) and "addsSet" or "keepsSet"
    elseif item.itemLevel < old.itemLevel then
        return weaker and "overall" or "stats"
    end
end

-- context: specID, primary, weights, maxLevel, tank, bestInSlot and trinketRank (both by itemID).
-- Returns { changes = { { slot, item, old, reason } }, suggestions = { { item, old } }, brokenSets }.
function Optimize.Plan(items, context)
    local worn = {}
    for _, item in ipairs(items) do
        if item.worn then
            worn[item.worn] = item
        end
    end
    context.worn = worn
    local wornCounts
    context.sets, wornCounts = valuedSets(items, worn, context)
    context.setValues = setValues(worn, context)

    local groups, suggestions = {}, {}
    singleGroups(items, context, groups)
    ringGroup(items, context, groups)
    weaponGroup(items, context, groups)
    local chosen = combine(groups, context)
    trinkets(items, context, chosen, suggestions)

    local changes, counts = {}, {}
    for slot = 1, OFF do
        local item = chosen[slot]
        if item and item.worn ~= slot then
            changes[#changes + 1] = { slot = slot, item = item, old = worn[slot] }
        end
        if item and item.setID then
            counts[item.setID] = (counts[item.setID] or 0) + 1
        end
    end
    for _, change in ipairs(changes) do
        change.reason = reasonFor(change.item, change.old, counts, wornCounts, context)
    end
    local brokenSets = {}
    for setID, count in pairs(wornCounts) do
        local now = counts[setID] or 0
        if bonuses(now) < bonuses(count) then
            brokenSets[#brokenSets + 1] = setID
        end
    end
    return { changes = changes, suggestions = suggestions, brokenSets = brokenSets }
end
