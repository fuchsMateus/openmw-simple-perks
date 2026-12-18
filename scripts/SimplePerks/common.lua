-- Helpers shared by the player, actor and global scripts.

local core = require('openmw.core')
local types = require('openmw.types')
local storage = require('openmw.storage')
local I = require('openmw.interfaces')

local M = {}

M.SECTION = 'SimplePerks'

function M.section()
    return storage.globalSection(M.SECTION)
end

--- Confirmed ranks as published by the global script (readable from any script).
function M.ranks()
    return M.section():get('ranks') or {}
end

function M.rank(ranks, id)
    return ranks[id] or 0
end

function M.isPlayer(obj)
    return obj ~= nil and types.Player.objectIsInstance(obj)
end

-- ------------------------------------------------------------------ weapons

local WT = types.Weapon.TYPE
local ONE_HANDED = {
    [WT.LongBladeOneHand] = true, [WT.BluntOneHand] = true, [WT.AxeOneHand] = true,
}
local TWO_HANDED = {
    [WT.LongBladeTwoHand] = true, [WT.BluntTwoClose] = true, [WT.BluntTwoWide] = true,
    [WT.SpearTwoWide] = true, [WT.AxeTwoHand] = true,
}
local SHORT_OR_RANGED = {
    [WT.ShortBladeOneHand] = true, [WT.MarksmanBow] = true, [WT.MarksmanCrossbow] = true,
    [WT.MarksmanThrown] = true, [WT.Arrow] = true, [WT.Bolt] = true,
}

function M.weaponRecord(weapon)
    if weapon == nil then return nil end
    local ok, rec = pcall(function() return types.Weapon.record(weapon) end)
    return ok and rec or nil
end

--- 'one', 'two', 'short' (short blade or ranged), 'hand' (hand-to-hand) or nil.
function M.weaponClass(attack)
    if attack.sourceType == 'ranged' then return 'short' end
    local rec = M.weaponRecord(attack.weapon)
    if not rec then
        if attack.sourceType == 'melee' and attack.weapon == nil then return 'hand' end
        return nil
    end
    if ONE_HANDED[rec.type] then return 'one' end
    if TWO_HANDED[rec.type] then return 'two' end
    if SHORT_OR_RANGED[rec.type] then return 'short' end
    return nil
end

--- Conjured (bound) items are always at full condition: they never count for Tempered.
function M.isBound(item)
    local ok, id = pcall(function() return item.recordId end)
    return ok and type(id) == 'string' and id:sub(1, 6) == 'bound_'
end

--- Fraction of the item's maximum condition, or nil when it has none (or it is conjured).
function M.conditionFraction(item)
    if item == nil or M.isBound(item) then return nil end
    local ok, frac = pcall(function()
        local rec = item.type.record(item)
        local max = rec.health
        if not max or max <= 0 then return nil end
        return types.Item.itemData(item).condition / max
    end)
    return ok and frac or nil
end

-- ------------------------------------------------------------------ armor

local ARMOR_SLOTS = {
    types.Actor.EQUIPMENT_SLOT.Helmet, types.Actor.EQUIPMENT_SLOT.Cuirass,
    types.Actor.EQUIPMENT_SLOT.LeftPauldron, types.Actor.EQUIPMENT_SLOT.RightPauldron,
    types.Actor.EQUIPMENT_SLOT.Greaves, types.Actor.EQUIPMENT_SLOT.Boots,
    types.Actor.EQUIPMENT_SLOT.LeftGauntlet, types.Actor.EQUIPMENT_SLOT.RightGauntlet,
    types.Actor.EQUIPMENT_SLOT.CarriedLeft,
}

--- What the actor wears: { pieces, shield, main, condition }.
-- `pieces` counts body armor only (not the shield). `main` is the class of the cuirass, or,
-- without one, the class worn on at least 3 pieces; nil otherwise. A lone helmet or shield
-- does not make a "heavy armor" character. `condition` is the average condition of the
-- worn body pieces (conjured armor ignored).
function M.armor(actor)
    local info = { pieces = 0, lightarmor = 0, mediumarmor = 0, heavyarmor = 0, shield = false, condSum = 0, condN = 0 }
    local eq = types.Actor.getEquipment(actor)
    local cuirassClass
    for _, slot in ipairs(ARMOR_SLOTS) do
        local item = eq[slot]
        if item and types.Armor.objectIsInstance(item) then
            local rec = types.Armor.record(item)
            if slot == types.Actor.EQUIPMENT_SLOT.CarriedLeft then
                if rec.type == types.Armor.TYPE.Shield then info.shield = true end
            else
                local skill = I.Combat and I.Combat.getArmorSkill and I.Combat.getArmorSkill(item)
                if info[skill] then
                    info[skill] = info[skill] + 1
                    info.pieces = info.pieces + 1
                    if slot == types.Actor.EQUIPMENT_SLOT.Cuirass then cuirassClass = skill end
                end
                local c = M.conditionFraction(item)
                if c then
                    info.condSum, info.condN = info.condSum + c, info.condN + 1
                end
            end
        end
    end
    if cuirassClass then
        info.main = cuirassClass
    else
        for _, k in ipairs({ 'heavyarmor', 'mediumarmor', 'lightarmor' }) do
            if info[k] >= 3 then info.main = k break end
        end
    end
    info.condition = info.condN > 0 and info.condSum / info.condN or nil
    return info
end

--- Same rule as the game (combat/common.lua adjustDamageForArmor).
local function afterArmor(damage, armorRating, minMult)
    if damage <= 0 then return 0 end
    return damage * math.max(damage / (damage + armorRating), minMult)
end

--- Pre-armor damage that ends up `mult` times the normal post-armor damage, so a "+10%"
-- perk gives +10% of what actually hurts instead of being amplified by the armor formula.
function M.armorAwareDamage(damage, mult, armorRating)
    if damage <= 0 or mult == 1 then return damage * mult end
    if not armorRating or armorRating <= 0 then return damage * mult end
    local minMult = core.getGMST('fCombatArmorMinMult') or 0.25
    local target = mult * afterArmor(damage, armorRating, minMult)
    local lo, hi = 0, math.max(damage, target / math.max(minMult, 0.01) + 1)
    for _ = 1, 40 do
        local mid = (lo + hi) / 2
        if afterArmor(mid, armorRating, minMult) < target then lo = mid else hi = mid end
    end
    return (lo + hi) / 2
end

-- ------------------------------------------------------------------ spells

local okCommon, spellCommon = pcall(require, 'scripts.omw.spellcasting.common')

--- Kind of the magic source of an ApplyMagicEffects call:
-- 'spell', 'item' (enchanted item or scroll), 'potion', 'ingredient' or nil.
function M.sourceKind(options)
    local id = options.id
    if id then
        if core.magic.spells.records[id] then return 'spell' end
        if types.Potion.records[id] then return 'potion' end
        if types.Ingredient.records[id] then return 'ingredient' end
    end
    if options.item or id then return 'item' end
    return nil
end

local function recordEffects(options)
    if not okCommon then return nil end
    local ok, rec = pcall(spellCommon.getMagicRecord, options.id)
    if ok and rec then return rec.effects end
    return nil
end

local function findEffect(list, index)
    for _, e in pairs(list) do
        if e.index == index then return e end
    end
end

--- Calls fn(effectParams, magicEffectRecord) for every effect of the cast and applies the
-- returned magnitude and duration multipliers. Entries given as plain indices are turned into
-- tables with the record's values first, so the engine still receives a valid list.
function M.scaleEffects(options, fn)
    if type(options.effects) ~= 'table' then return end
    local effects = recordEffects(options)
    if not effects then return end
    for i, entry in ipairs(options.effects) do
        local index = type(entry) == 'table' and entry.index or entry
        local base = findEffect(effects, index)
        if base and base.effect then
            local magMult, durMult = fn(base, base.effect)
            if (magMult and magMult ~= 1) or (durMult and durMult ~= 1) then
                if type(entry) ~= 'table' then
                    entry = {
                        index = index,
                        magnitudeMin = base.magnitudeMin,
                        magnitudeMax = base.magnitudeMax,
                        duration = base.duration,
                    }
                end
                if magMult and magMult ~= 1 then
                    entry.magnitudeMin = (entry.magnitudeMin or base.magnitudeMin or 0) * magMult
                    entry.magnitudeMax = (entry.magnitudeMax or base.magnitudeMax or 0) * magMult
                end
                if durMult and durMult ~= 1 then
                    entry.duration = (entry.duration or base.duration or 0) * durMult
                end
                options.effects[i] = entry
            end
        end
    end
end

return M
