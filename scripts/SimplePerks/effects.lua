-- Perk effects that live on the player: permanent abilities, damage taken, dodging,
-- spells the player receives, and skill progression.

local player = require('openmw.self')
local core = require('openmw.core')
local types = require('openmw.types')
local I = require('openmw.interfaces')

local Common = require('scripts.SimplePerks.common')

local Actor = types.Actor

--- Abilities (from SimplePerks.omwaddon) granted by a perk at a minimum rank.
local ABILITIES = {
    { perk = 'veteran', rank = 1, spell = 'simpleperks_veteran' },
    { perk = 'shieldbearer', rank = 1, spell = 'simpleperks_shieldbearer' },
    { perk = 'locksmith', rank = 1, spell = 'simpleperks_locksmith' },
    { perk = 'haggler', rank = 1, spell = 'simpleperks_haggler' },
    { perk = 'artisansTouch', rank = 1, spell = 'simpleperks_artisans_touch' },
    { perk = 'arcaneTraining', rank = 1, spell = 'simpleperks_arcane_training_1' },
    { perk = 'arcaneTraining', rank = 2, spell = 'simpleperks_arcane_training_2' },
    { perk = 'masterArtisan', rank = 1, spell = 'simpleperks_master_artisan' },
}

local ARTISAN_SKILLS = { armorer = true, alchemy = true, enchant = true, mercantile = true, speechcraft = true }
local SHIELDS = { shield = true, fireshield = true, lightningshield = true, frostshield = true }
local WARDS = { reflect = true, spellabsorption = true }

--- Reflect and Spell Absorption at 100 make you immune to magic: the Mystic Ward bonus never
-- takes the total (what is already active plus this spell) past 90.
local WARD_CAP = 90
local function capWard(effectId, params, mult)
    local ok, active = pcall(function() return Actor.activeEffects(player):getEffect(effectId).magnitude end)
    active = ok and active or 0
    local mag = params.magnitudeMax or 0
    if mag <= 0 then return mult end
    local allowed = (WARD_CAP - active) / mag
    return math.max(1, math.min(mult, allowed))
end

local Effects = {}
Effects.__index = Effects

function Effects.new(st)
    local e = setmetatable({ st = st, dialogueNpc = nil, missingPlugin = false }, Effects)
    e:registerHandlers()
    return e
end

function Effects:R(id)
    return self.st:confirmedRank(id)
end

--- Called after loading and after every confirm. Idempotent: makes the player's perk
-- abilities match the confirmed ranks exactly, whatever the save had before (abilities of
-- perks that are gone, of a renamed perk from an older version, or left after the perk data
-- was lost), then publishes the ranks for the other scripts.
function Effects:apply()
    local spells = Actor.spells(player)
    local wanted = {}
    for _, a in ipairs(ABILITIES) do
        if self:R(a.perk) >= a.rank then wanted[a.spell] = true end
    end
    local has = {}
    local stale = {}
    for _, sp in pairs(spells) do
        local id = sp.id
        if id:sub(1, 10) == 'simpleperks_' then
            if wanted[id] then has[id] = true else stale[#stale + 1] = id end
        end
    end
    for _, id in ipairs(stale) do spells:remove(id) end
    for id in pairs(wanted) do
        if not has[id] then
            if core.magic.spells.records[id] then
                spells:add(id)
            elseif not self.missingPlugin then
                self.missingPlugin = true
                print('[SimplePerks] SimplePerks.omwaddon is not loaded: ability ' .. id .. ' is missing.')
            end
        end
    end
    local ranks = {}
    for id, r in pairs(self.st.confirmed) do ranks[id] = r end
    core.sendGlobalEvent('SimplePerks_SetRanks', { ranks = ranks })
end

-- ------------------------------------------------------------------ damage taken

function Effects:onHit(attack)
    if not attack.attacker or not attack.successful then return end
    local R = function(id) return self:R(id) end
    local physical = attack.sourceType == 'melee' or attack.sourceType == 'ranged'
    if not physical then return end

    -- Evasion and Second Wind
    if R('cunning') > 0 and math.random() < 0.05 then
        attack.successful = false
        if R('cunning') >= 2 then
            local fatigue = Actor.stats.dynamic.fatigue(player)
            fatigue.current = math.min(fatigue.base + (fatigue.modifier or 0), fatigue.current + 10)
        end
        return
    end

    local armor = Common.armor(player)
    local reduction = 0
    if R('veteran') >= 2 then reduction = reduction + 0.05 end
    if armor.main == 'heavyarmor' or armor.main == 'mediumarmor' then
        reduction = reduction + 0.04 * R('armorTraining')
    elseif armor.main == 'lightarmor' then
        reduction = reduction + 0.04 * R('lightArmor')
    end
    if armor.pieces == 0 and not armor.shield and R('mageArmor') > 0 then
        reduction = reduction + 0.15
    end
    if R('tempered') > 0 and armor.condition and armor.condition > 0.9 then
        reduction = reduction + 0.05
    end
    local bulwark = R('bulwark') > 0 and armor.shield
        and (armor.main == 'heavyarmor' or armor.main == 'mediumarmor')
    if bulwark and attack.sourceType == 'ranged' then
        reduction = reduction + 0.15
    end

    -- the game's knockdown roll uses the damage before any reduction
    local rawHealth = attack.damage and attack.damage.health or 0
    if reduction > 0 and attack.damage then
        local m = math.max(0, 1 - reduction)
        -- a share of the damage that gets through armor, not of the raw damage
        if attack.damage.health then
            local ar = (not attack.ignoreArmor) and I.Combat.getArmorRating and I.Combat.getArmorRating() or 0
            attack.damage.health = Common.armorAwareDamage(attack.damage.health, m, ar)
        end
        if attack.damage.fatigue then attack.damage.fatigue = attack.damage.fatigue * m end
    end

    -- Bulwark: half the chance to be knocked down. Half of the hits that would knock you down
    -- only make you flinch: same rule as the game, rolled here with the knockdown halved.
    if bulwark and not attack.ignoreStagger and rawHealth > 0 then
        attack.ignoreStagger = true
        local raw = rawHealth
        local agility = Actor.stats.attributes.agility(player).modified
        local agilityTerm = agility * core.getGMST('fKnockDownMult')
        local knockdownTerm = agility * core.getGMST('iKnockDownOddsMult') * 0.01 + core.getGMST('iKnockDownOddsBase')
        local roll = math.random(0, 99)
        if agilityTerm <= raw and knockdownTerm <= roll and math.random() < 0.5 then
            Actor.setKnockedDown(player, true)
        else
            Actor.setHitRecovery(player, true)
        end
    end
end

-- ------------------------------------------------------------------ spells received

function Effects:onApplyMagic(options)
    if options.isReflect then return end
    local R = function(id) return self:R(id) end
    local fromSelf = Common.isPlayer(options.caster)
    local kind = Common.sourceKind(options)
    local armor
    Common.scaleEffects(options, function(params, effect)
        local mag, dur = 1, 1
        if fromSelf then
            if kind == 'spell' then
                if effect.school == 'restoration' then mag = mag + 0.05 * R('mender') end
                if effect.school == 'destruction' then mag = mag + 0.05 * R('ruin') end
            end
            if kind == 'item' then mag = mag + 0.05 * R('empowered') end
            if kind == 'spell' and SHIELDS[effect.id] and R('warding') > 0 then mag = mag * 1.25 end
            if kind == 'spell' and WARDS[effect.id] and R('mysticWard') > 0 then
                mag = mag * capWard(effect.id, params, 1.25)
            end
            if effect.id:find('summon', 1, true) or effect.id:find('bound', 1, true) then
                dur = dur * (1 + 0.25 * R('summoner'))
            end
        end
        -- Restore effects are left alone: longer would just mean more healing
        if kind == 'potion' and not effect.harmful and effect.id:sub(1, 7) ~= 'restore' then
            dur = dur * (1 + 0.10 * R('potentDraughts'))
        end
        if (kind == 'potion' or kind == 'ingredient') and effect.harmful and R('purity') > 0 then
            mag = mag * 0.5
        end
        if options.caster and not fromSelf and (kind == 'spell' or kind == 'item')
            and effect.harmful and R('mageArmor') > 0 then
            armor = armor or Common.armor(player)
            if armor.pieces == 0 and not armor.shield then mag = mag * 0.85 end
        end
        return mag, dur
    end)
end

-- ------------------------------------------------------------------ skills

function Effects:onSkillUsed(skillId, params)
    local SP = I.SkillProgression
    if ARTISAN_SKILLS[skillId] and self:R('artisansTouch') >= 2 and params.skillGain then
        params.skillGain = params.skillGain * 1.10
    end
    if skillId == 'block' and params.useType == SP.SKILL_USE_TYPES.Block_Success and self:R('riposte') > 0 then
        core.sendGlobalEvent('SimplePerks_Riposte', { untilTime = core.getSimulationTime() + 3 })
    end
    if skillId == 'speechcraft' and params.useType == SP.SKILL_USE_TYPES.Speechcraft_Success
        and self:R('silverTongue') > 0 and self.dialogueNpc then
        core.sendGlobalEvent('SimplePerks_Disposition', {
            npc = self.dialogueNpc, player = player, amount = 2 * self:R('silverTongue'),
        })
    end
end

function Effects:onUiModeChanged(data)
    if data.newMode == 'Dialogue' and data.arg and types.NPC.objectIsInstance(data.arg) then
        self.dialogueNpc = data.arg
    elseif data.newMode == nil then
        self.dialogueNpc = nil
    end
end

-- ------------------------------------------------------------------ Vanish

function Effects:onVanish(data)
    local magnitude = ({ 20, 35, 50 })[math.min(3, math.max(1, data.rank or self:R('vanish')))]
    if not core.magic.spells.records['simpleperks_vanish'] then return end
    -- a new kill renews the effect instead of being ignored while the old one runs
    local active = Actor.activeSpells(player)
    local old = {}
    for _, sp in pairs(active) do
        if sp.id == 'simpleperks_vanish' then old[#old + 1] = sp.activeSpellId end
    end
    for _, id in ipairs(old) do active:remove(id) end
    active:add({
        id = 'simpleperks_vanish',
        effects = { { index = 0, magnitudeMin = magnitude, magnitudeMax = magnitude, duration = 5 } },
    })
end

function Effects:registerHandlers()
    I.Combat.addOnHitHandler(function(attack) self:onHit(attack) end)
    I.SpellCasting.addApplyMagicEffectsHandler(function(options) self:onApplyMagic(options) end)
    I.SkillProgression.addSkillUsedHandler(function(skillId, params) self:onSkillUsed(skillId, params) end)
end

function Effects:onFrame() end
function Effects:onUpdate(dt) end

return Effects
