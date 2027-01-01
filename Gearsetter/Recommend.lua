-- Works out the recommended gear and equips it one item at a time.
local _, ns = ...

local Recommend = {}
ns.Recommend = Recommend

local PAUSE = 0.1 -- lets the game finish moving one item before the next starts
local MAX_STEPS = 40
local MAX_FAILURES = 2
local PRIMARY = { [LE_UNIT_STAT_STRENGTH] = "Strength", [LE_UNIT_STAT_AGILITY] = "Agility" }
local TIERS = { S = 1, A = 2, B = 3, C = 4, D = 5, E = 6, F = 7 }
local OTHER_TIER = 4 -- lists such as "Defensive trinkets" that have no letter
local SLOT_NAMES = {
    HEADSLOT,
    NECKSLOT,
    SHOULDERSLOT,
    nil,
    CHESTSLOT,
    WAISTSLOT,
    LEGSSLOT,
    FEETSLOT,
    WRISTSLOT,
    HANDSSLOT,
    FINGER0SLOT,
    FINGER1SLOT,
    TRINKET0SLOT,
    TRINKET1SLOT,
    BACKSLOT,
    MAINHANDSLOT,
    SECONDARYHANDSLOT,
}

-- Binds the player turned down. Only the Gear page asks about them again before a /reload.
local declined = {}
-- The equip run in progress, or nil.
local run

local function guideItems(spec)
    local bestInSlot, trinketRank = {}, {}
    for _, list in ipairs(spec.bis) do
        for _, item in ipairs(list.items) do
            bestInSlot[item.id] = true
        end
    end
    for _, group in ipairs(spec.trinketTiers) do
        for _, tier in ipairs(group.tiers) do
            local rank = TIERS[tier.name:match("^(%u)%-? Tier")] or OTHER_TIER
            for _, item in ipairs(tier.items) do
                trinketRank[item.id] = math.min(rank, trinketRank[item.id] or rank)
            end
        end
    end
    return bestInSlot, trinketRank
end

local function context()
    local specID, subTreeID = ns.PlayerSpec()
    local spec = ns.specs[specID]
    if not spec then
        return nil, "No guide for this character yet. Choose a specialization first."
    end
    local index = C_SpecializationInfo.GetSpecialization()
    local primary = PRIMARY[select(6, C_SpecializationInfo.GetSpecializationInfo(index))] or "Intellect"
    local bestInSlot, trinketRank = guideItems(spec)
    local saved = ns.SavedPriorities(specID)
    local list = ns.Priorities.Active(spec, subTreeID, saved)
    return {
        specID = specID,
        primary = primary,
        weights = ns.Score.Weights(ns.Priorities.Steps(list, saved), primary),
        maxLevel = GameRulesUtil.IsPlayerAtEffectiveMaxLevel(),
        tank = spec.role == "tank",
        bestInSlot = bestInSlot,
        trinketRank = trinketRank,
    }
end

-- skip(item) leaves an item out, on top of the blacklist. Returns nil and a reason if there is no plan.
local function plan(skip)
    local settings, reason = context()
    if not settings then
        return nil, reason
    end
    local items, complete = ns.Gear.Collect(settings.specID)
    if not complete then
        return nil, "The game is still loading some of your items. Try again in a moment."
    end
    local kept = {}
    for _, item in ipairs(items) do
        if item.worn or not (ns.Blacklist.Has(item.itemID) or skip(item)) then
            kept[#kept + 1] = item
        end
    end
    return ns.Optimize.Plan(kept, settings)
end

local function describe(item)
    return ("%s (%d)"):format(item.link, item.itemLevel)
end

-- Short enough for the Gear page's last column.
local REASONS = {
    addsSet = "Adds set bonus",
    keepsSet = "Keeps set bonus",
    overall = "Better overall",
    stats = "Better stats",
}

local function describeChange(change)
    local text = ("%s: %s"):format(SLOT_NAMES[change.slot], describe(change.item))
    if change.old then
        text = text .. " replaces " .. describe(change.old)
        if change.reason then
            text = ("%s (%s)"):format(text, REASONS[change.reason]:lower())
        end
    end
    return text
end

local function setNote(setID)
    return ("This ends a %s set bonus. The new gear looks better anyway."):format(
        C_Item.GetItemSetInfo(setID)
    )
end

local function printSuggestions(result)
    for _, suggestion in ipairs(result.suggestions) do
        ns.Print(
            ("Worth a look: your guide ranks %s above %s."):format(
                describe(suggestion.item),
                describe(suggestion.old)
            )
        )
    end
end

-- What the Gear page shows. Returns nil and a reason if there is no plan yet, otherwise
--   changes, suggestions   lists of { slotName, item, old, note }
--   notes                  lines of text
function Recommend.Preview()
    local result, reason = plan(function()
        return false
    end)
    if not result then
        return nil, reason
    end
    local preview = { changes = {}, suggestions = {}, notes = {} }
    for i, change in ipairs(result.changes) do
        preview.changes[i] = {
            slotName = SLOT_NAMES[change.slot],
            item = change.item,
            old = change.old,
            note = change.item.binds and "Asks to bind" or REASONS[change.reason],
        }
    end
    for i, suggestion in ipairs(result.suggestions) do
        preview.suggestions[i] = { slotName = TRINKET0SLOT, item = suggestion.item, old = suggestion.old }
    end
    for i, setID in ipairs(result.brokenSets) do
        preview.notes[i] = setNote(setID)
    end
    return preview
end

local function failures(item)
    return run.failed[item.link] or 0
end

-- The next change to make. Gear that is already bound comes first, so a player who turns down
-- every bind still ends up in their best bound gear.
local function nextChange()
    local result, reason
    for _, allowBinds in ipairs({ false, true }) do
        result, reason = plan(function(item)
            return declined[item.link] or failures(item) >= MAX_FAILURES or (item.binds and not allowBinds)
        end)
        if not result then
            ns.Print(reason)
            return nil, nil
        end
        -- Ask about binds before anything that only makes sense alongside them, and leave items
        -- that failed once until last.
        table.sort(result.changes, function(a, b)
            local aFailed, bFailed = failures(a.item), failures(b.item)
            if aFailed ~= bFailed then
                return aFailed < bFailed
            elseif (a.item.binds or false) ~= (b.item.binds or false) then
                return a.item.binds or false
            end
            return a.slot < b.slot
        end)
        if result.changes[1] then
            return result.changes[1], result
        end
    end
    return nil, result
end

local step

local function stop(result)
    for link, count in pairs(run.failed) do
        if count >= MAX_FAILURES then
            ns.Print("The game would not equip " .. link .. ". Check that you have a free bag slot.")
        end
    end
    if result then
        if run.changed > 0 then
            ns.Print(("Done. Changed %d %s."):format(run.changed, run.changed == 1 and "item" or "items"))
        else
            ns.Print("You are already wearing the best gear you have.")
        end
        printSuggestions(result)
        ns.Equip.SaveSet()
    end
    run = nil
end

function step()
    local change, result = nextChange()
    run.steps = run.steps + 1
    if not change or run.steps > MAX_STEPS then
        stop(result)
        return
    end
    for _, setID in ipairs(result.brokenSets) do
        if not run.warned[setID] then
            run.warned[setID] = true
            ns.Print(setNote(setID))
        end
    end
    local item = change.item
    local started = ns.Equip.FromBag(item.bag, item.bagSlot, change.slot, function(outcome)
        if outcome == "equipped" then
            run.changed = run.changed + 1
            ns.Print(describeChange(change))
        elseif outcome == "cancelled" then
            declined[item.link] = true
            ns.Print(
                "Kept "
                    .. item.link
                    .. " in your bags. To be asked again, use the Equip button in /gearsetter plan."
            )
        else
            run.failed[item.link] = failures(item) + 1
        end
        C_Timer.After(PAUSE, step)
    end)
    if not started then
        stop()
    end
end

-- askAgain: also ask about binds the player turned down earlier.
function Recommend.Equip(askAgain)
    if run then
        ns.Print("Still working on it. If the game is asking about an item, answer that first.")
        return
    end
    if askAgain then
        declined = {}
    end
    run = { failed = {}, warned = {}, changed = 0, steps = 0 }
    step()
end
