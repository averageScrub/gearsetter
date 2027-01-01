-- Which weapon setups each spec can fight with. No WoW API calls.
-- Checked against the weapon types in every guide's best in slot lists for 12.1.7.
local _, ns = ...

local Weapons = {}
ns.Weapons = Weapons

local DAGGER = 15

local TWO_HAND = { twoHand = true }
local DUAL = { dual = true }
local EITHER = { twoHand = true, dual = true }
local SHIELD = { shield = true }
local RANGED = { ranged = true }
local CASTER = { twoHand = true, holdable = true }
local SHAMAN = { twoHand = true, holdable = true, shield = true }

local SETUPS = {
    [250] = TWO_HAND, -- Blood
    [251] = EITHER, -- Frost Death Knight
    [252] = TWO_HAND, -- Unholy
    [577] = DUAL, -- Havoc
    [581] = DUAL, -- Vengeance
    [1480] = DUAL, -- Devourer
    [102] = CASTER, -- Balance
    [103] = TWO_HAND, -- Feral
    [104] = TWO_HAND, -- Guardian
    [105] = CASTER, -- Restoration Druid
    [1467] = CASTER, -- Devastation
    [1468] = CASTER, -- Preservation
    [1473] = CASTER, -- Augmentation
    [253] = RANGED, -- Beast Mastery
    [254] = RANGED, -- Marksmanship
    [255] = EITHER, -- Survival
    [62] = CASTER, -- Arcane
    [63] = CASTER, -- Fire
    [64] = CASTER, -- Frost Mage
    [268] = EITHER, -- Brewmaster
    [269] = EITHER, -- Windwalker
    [270] = CASTER, -- Mistweaver
    [65] = { shield = true, holdable = true }, -- Holy Paladin
    [66] = SHIELD, -- Protection Paladin
    [70] = TWO_HAND, -- Retribution
    [256] = CASTER, -- Discipline
    [257] = CASTER, -- Holy Priest
    [258] = CASTER, -- Shadow
    [259] = { dual = true, mainType = DAGGER, offType = DAGGER }, -- Assassination
    [260] = DUAL, -- Outlaw
    [261] = { dual = true, mainType = DAGGER }, -- Subtlety
    [262] = SHAMAN, -- Elemental
    [263] = DUAL, -- Enhancement
    [264] = SHAMAN, -- Restoration Shaman
    [265] = CASTER, -- Affliction
    [266] = CASTER, -- Demonology
    [267] = CASTER, -- Destruction
    [71] = TWO_HAND, -- Arms
    [72] = { dual = true, dualTwoHand = true }, -- Fury
    [73] = SHIELD, -- Protection Warrior
}

local WAND = 19
local FISHING_POLE = 20
-- Fury can hold any two-hander in one hand except a staff.
local STAFF = 10

-- "twoHand", "ranged", "main", "off", "either", "shield", "holdable", or nil if not a weapon.
function Weapons.Kind(item)
    local loc, subclass = item.equipLoc, item.subclassID
    if loc == "INVTYPE_2HWEAPON" then
        return subclass ~= FISHING_POLE and "twoHand" or nil
    elseif loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then
        return subclass == WAND and "main" or "ranged"
    end
    return ({
        INVTYPE_WEAPON = "either",
        INVTYPE_WEAPONMAINHAND = "main",
        INVTYPE_WEAPONOFFHAND = "off",
        INVTYPE_SHIELD = "shield",
        INVTYPE_HOLDABLE = "holdable",
    })[loc]
end

-- Shares of weapon damage that count. At equal item level a two-hander and a pair come out even,
-- because the guides treat them as close. One-handers have 3/4 of a two-hander's damage.
local PAIR_MAIN, PAIR_OFF = 8 / 9, 4 / 9
local BIG_PAIR_MAIN, BIG_PAIR_OFF = 2 / 3, 1 / 3

-- How a main hand and optional off hand work together for a spec. Returns whether the spec can
-- fight properly with them, and the damage share of each hand.
function Weapons.Judge(specID, main, off)
    local setup = SETUPS[specID]
    local mainKind, offKind = Weapons.Kind(main), off and Weapons.Kind(off)
    if not off then
        local whole = mainKind == "twoHand" or mainKind == "ranged"
        return setup[mainKind] == true, whole and 1 or PAIR_MAIN, 0
    elseif mainKind == "twoHand" and offKind == "twoHand" then
        return setup.dualTwoHand == true, BIG_PAIR_MAIN, BIG_PAIR_OFF
    end
    local proper = setup[offKind] == true
    if offKind == "either" or offKind == "off" then
        proper = setup.dual == true
            and (not setup.mainType or main.subclassID == setup.mainType)
            and (not setup.offType or off.subclassID == setup.offType)
    end
    return proper, PAIR_MAIN, PAIR_OFF
end

-- Whether the game allows these two together at all.
function Weapons.CanPair(specID, main, off)
    local setup = SETUPS[specID]
    local mainKind, offKind = Weapons.Kind(main), Weapons.Kind(off)
    if mainKind == "twoHand" or offKind == "twoHand" then
        return setup.dualTwoHand == true
            and mainKind == offKind
            and main.subclassID ~= STAFF
            and off.subclassID ~= STAFF
    end
    if mainKind ~= "main" and mainKind ~= "either" then
        return false
    elseif offKind == "either" or offKind == "off" then
        return setup.dual == true
    end
    return offKind == "shield" or offKind == "holdable"
end

Weapons.SETUPS = SETUPS
