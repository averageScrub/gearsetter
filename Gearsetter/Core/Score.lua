-- Turns stats into one number for comparing items. No WoW API calls.
-- Guides give an order, not weights, so every number here is a house rule and approximate.
local _, ns = ...

local Score = {}
ns.Score = Score

local PRIMARY = 1
-- Guides agree secondaries are close in value, so the best starts here and each ">" steps down a
-- little. Stats joined by ">=" step down half as much.
local BEST_SECONDARY = 0.6
local STEP = 0.05
-- Enough to order items that have no useful stats, without outweighing stats.
local ITEM_LEVEL = 0.01
-- One point of weapon damage per second is worth 6 attack power, and so 6 of the primary stat.
local WEAPON_DAMAGE = 6

local SECONDARY_KEYS = {
    ["Critical Strike"] = "ITEM_MOD_CRIT_RATING_SHORT",
    Haste = "ITEM_MOD_HASTE_RATING_SHORT",
    Mastery = "ITEM_MOD_MASTERY_RATING_SHORT",
    Versatility = "ITEM_MOD_VERSATILITY",
}
local PRIMARY_KEYS = {
    Strength = "ITEM_MOD_STRENGTH_SHORT",
    Agility = "ITEM_MOD_AGILITY_SHORT",
    Intellect = "ITEM_MOD_INTELLECT_SHORT",
}

-- Weight per stat key for a guide's stat list. A stat listed twice ("Haste until 22%", then Haste
-- again later) keeps its first place, since gear swaps should not flip as the limit is crossed.
function Score.Weights(priority, primary)
    local weights = { [PRIMARY_KEYS[primary]] = PRIMARY }
    local value = BEST_SECONDARY
    for _, step in ipairs(priority) do
        local key = SECONDARY_KEYS[step.stat]
        if key then
            weights[key] = weights[key] or value
            value = value - (step.next == ">=" and STEP / 2 or STEP)
        end
    end
    return weights
end

function Score.Stats(stats, weights)
    local total = 0
    for key, weight in pairs(weights) do
        total = total + (stats[key] or 0) * weight
    end
    return total
end

function Score.Item(item, weights)
    return Score.Stats(item.stats, weights) + item.itemLevel * ITEM_LEVEL
end

-- Weapon damage only matters to Strength and Agility specs. share is how much of the weapon's
-- damage counts in the hand and setup it would be used in.
function Score.WeaponDamage(item, primary, share)
    if primary == "Intellect" then
        return 0
    end
    return (item.stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or 0) * WEAPON_DAMAGE * share
end
