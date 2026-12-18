-- Global script: publishes the player's perk ranks and shared combat state to every script,
-- and does the few changes only a global script may do (item charge, NPC disposition).

local core = require('openmw.core')
local types = require('openmw.types')
local storage = require('openmw.storage')

local Common = require('scripts.SimplePerks.common')

local section = storage.globalSection(Common.SECTION)
-- the player script sends the ranks again after every load, so nothing here needs saving
section:setLifeTime(storage.LIFE_TIME.Temporary)

local function setRanks(data)
    section:set('ranks', data.ranks or {})
end

-- Riposte: the player blocked; the next one-handed hit before `untilTime` gets the bonus.
local function riposte(data)
    section:set('riposteUntil', data.untilTime or 0)
end

local function riposteUsed()
    section:set('riposteUntil', 0)
end

-- Relentless: consecutive hits on the same target.
local function relentless(data)
    section:set('relentlessTarget', data.target)
    section:set('relentlessCount', data.count or 0)
    section:set('relentlessTime', data.time or 0)
end

-- Soul Feeder: give back 5% of the weapon's enchantment charge.
local function soulFeed(data)
    local weapon = data.weapon
    if not weapon or not weapon:isValid() then return end
    local ok, err = pcall(function()
        local rec = types.Weapon.record(weapon)
        if not rec.enchant or rec.enchant == '' then return end
        local ench = core.magic.enchantments.records[rec.enchant]
        if not ench or not ench.charge or ench.charge <= 0 then return end
        local itemData = types.Item.itemData(weapon)
        local current = itemData.enchantmentCharge
        if current == nil or current < 0 then current = ench.charge end
        itemData.enchantmentCharge = math.min(ench.charge, current + ench.charge * (data.fraction or 0.05))
    end)
    if not ok then print('[SimplePerks] Soul Feeder: ' .. tostring(err)) end
end

-- Silver Tongue: extra disposition after a successful persuasion.
local function disposition(data)
    if not data.npc or not data.npc:isValid() or not data.player then return end
    if not types.NPC.objectIsInstance(data.npc) then return end
    -- never past 100: a stock of disposition above the cap would shield from later penalties
    local current = types.NPC.getBaseDisposition(data.npc, data.player)
    local amount = math.min(data.amount or 0, 100 - current)
    if amount > 0 then
        types.NPC.modifyBaseDisposition(data.npc, data.player, amount)
    end
end

return {
    eventHandlers = {
        SimplePerks_SetRanks = setRanks,
        SimplePerks_Riposte = riposte,
        SimplePerks_RiposteUsed = riposteUsed,
        SimplePerks_Relentless = relentless,
        SimplePerks_SoulFeed = soulFeed,
        SimplePerks_Disposition = disposition,
    },
}
