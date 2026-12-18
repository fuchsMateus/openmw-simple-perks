-- NPC and creature script: applies the player's perks when the player hits or casts on them.
-- Runs on the target because that is where the engine resolves hits and spells.

local self = require('openmw.self')
local core = require('openmw.core')
local types = require('openmw.types')
local I = require('openmw.interfaces')

local Common = require('scripts.SimplePerks.common')

local section = Common.section()

-- kill watch for Vanish: set when the player lands a hit
local watch

local KNOCKDOWN_COOLDOWN = 4
local nextKnockdown = 0

--- Knocks this actor down; the game's own stagger roll is then skipped so it cannot
-- replace the knockdown with a simple flinch. A short cooldown prevents chaining knockdowns.
local function tryKnockdown(attack, chance)
    local now = core.getSimulationTime()
    if now < nextKnockdown then return end
    if math.random() < chance then
        types.Actor.setKnockedDown(self, true)
        attack.ignoreStagger = true
        nextKnockdown = now + KNOCKDOWN_COOLDOWN
    end
end

local function isLevitating(actor)
    local ok, mag = pcall(function()
        return types.Actor.activeEffects(actor):getEffect(core.magic.EFFECT_TYPE.Levitate).magnitude
    end)
    return ok and (mag or 0) > 0
end

--- Followers, escorts and summons of the player: never count as "enemies".
local function followsPlayer(player)
    local pkg = I.AI and I.AI.getActivePackage and I.AI.getActivePackage()
    return pkg and (pkg.type == 'Follow' or pkg.type == 'Escort') and pkg.target == player
end

local RELENTLESS_TIMEOUT = 5

local function onHit(attack)
    local player = attack.attacker
    if not Common.isPlayer(player) then return end
    -- only real weapon and hand-to-hand hits (not reflected damage or scripted hits)
    if attack.sourceType ~= 'melee' and attack.sourceType ~= 'ranged' then return end
    -- the perks belong to the player's own body: not to the werewolf form
    if types.NPC.isWerewolf(player) then return end
    local ranks = Common.ranks()
    local R = function(id) return ranks[id] or 0 end
    local now = core.getSimulationTime()

    -- Relentless counts hits and misses on the same target, and fades after a pause
    local relCount = section:get('relentlessCount') or 0
    if section:get('relentlessTarget') ~= self.id or now - (section:get('relentlessTime') or 0) > RELENTLESS_TIMEOUT then
        relCount = 0
    end

    if not attack.successful then
        if R('relentless') > 0 and relCount > 0 then
            core.sendGlobalEvent('SimplePerks_Relentless', { target = self.id, count = 0, time = now })
        end
        return
    end

    local class = Common.weaponClass(attack)
    local mult = 1

    if class == 'one' then
        mult = mult + 0.05 * R('oneHanded')
        if R('riposte') > 0 and (section:get('riposteUntil') or 0) >= now then
            mult = mult + 0.25
            core.sendGlobalEvent('SimplePerks_RiposteUsed', {})
        end
    elseif class == 'two' then
        mult = mult + 0.05 * R('twoHanded')
    elseif class == 'short' then
        mult = mult + 0.05 * R('precision')
        if R('finishingBlow') > 0 then
            local hp = types.Actor.stats.dynamic.health(self)
            if hp.base > 0 and hp.current / hp.base < 0.25 then
                mult = mult + 0.5
            end
        end
        if R('weakSpot') > 0 and math.random() < 0.15 then
            attack.ignoreArmor = true
        end
    end

    if R('relentless') > 0 and class ~= nil then
        mult = mult + 0.05 * math.min(relCount, 3)
        core.sendGlobalEvent('SimplePerks_Relentless', { target = self.id, count = relCount + 1, time = now })
    end

    if R('deathFromAbove') > 0 and attack.sourceType == 'melee' and not types.Actor.isOnGround(player)
        and not types.Actor.isSwimming(player) and not isLevitating(player) then
        mult = mult + 0.25
    end

    if R('tempered') > 0 and attack.weapon and class ~= 'hand' then
        local c = Common.conditionFraction(attack.weapon)
        if c and c > 0.9 then mult = mult + 0.10 end
    end

    if mult ~= 1 and attack.damage then
        -- the bonus is a share of the damage that gets through armor, not of the raw damage
        local ar = (not attack.ignoreArmor) and I.Combat.getArmorRating and I.Combat.getArmorRating() or 0
        if attack.damage.health then
            attack.damage.health = Common.armorAwareDamage(attack.damage.health, mult, ar)
        end
        if class == 'hand' and attack.damage.fatigue then
            attack.damage.fatigue = attack.damage.fatigue * mult
        end
    end

    local fullStrength = (attack.strength or 0) >= 0.95
    if fullStrength and class == 'hand' and R('brawler') > 0 then
        tryKnockdown(attack, 0.20)
    elseif fullStrength and class == 'two' and R('juggernaut') > 0 and Common.armor(player).main == 'heavyarmor' then
        tryKnockdown(attack, 0.15)
    end

    -- Soul Feeder: a hit with an enchanted weapon sometimes gives back some charge
    if R('soulFeeder') > 0 and attack.weapon and math.random() < 0.10 then
        local rec = Common.weaponRecord(attack.weapon)
        if rec and rec.enchant and rec.enchant ~= '' then
            core.sendGlobalEvent('SimplePerks_SoulFeed', { weapon = attack.weapon, fraction = 0.05 })
        end
    end

    if R('vanish') > 0 and not followsPlayer(player) then
        local pkg = I.AI and I.AI.getActivePackage and I.AI.getActivePackage()
        watch = {
            untilTime = now + 0.5,
            notInCombat = not (pkg and pkg.type == 'Combat'),
            player = player,
        }
    end
end

-- ------------------------------------------------------------------ spells cast by the player

local ILLUSION, DESTRUCTION, RESTORATION = 'illusion', 'destruction', 'restoration'

local function onApplyMagic(options)
    if options.isReflect or not Common.isPlayer(options.caster) then return end
    local ranks = Common.ranks()
    local R = function(id) return ranks[id] or 0 end
    local kind = Common.sourceKind(options)
    local hostile = false
    Common.scaleEffects(options, function(params, effect)
        if effect.harmful then hostile = true end
        local mag, dur = 1, 1
        if kind == 'spell' then
            if effect.school == DESTRUCTION then mag = mag + 0.05 * R('ruin') end
            if effect.school == RESTORATION then mag = mag + 0.05 * R('mender') end
            if effect.school == ILLUSION and R('mesmer') > 0 then dur = dur * 1.25 end
        elseif kind == 'item' then
            mag = mag + 0.05 * R('empowered')
        end
        return mag, dur
    end)
    if hostile and R('spellpierce') > 0 then
        options.ignoreReflect = true
        options.ignoreSpellAbsorption = true
    end
end

-- ------------------------------------------------------------------ kills

local function onUpdate()
    if not watch then return end
    if core.getSimulationTime() > watch.untilTime then
        watch = nil
        return
    end
    if types.Actor.isDead(self) then
        local w = watch
        watch = nil
        local ranks = Common.ranks()
        if (ranks.vanish or 0) > 0 and w.notInCombat and w.player:isValid() then
            w.player:sendEvent('SimplePerks_Vanish', { rank = ranks.vanish })
        end
    end
end

I.Combat.addOnHitHandler(onHit)
I.SpellCasting.addApplyMagicEffectsHandler(onApplyMagic)

return {
    engineHandlers = {
        onUpdate = onUpdate,
    },
}
