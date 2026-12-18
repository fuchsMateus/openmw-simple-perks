-- Perk definitions: names, ranks, requirements and descriptions.
-- Positions and connections live in layout.lua (generated from tools/layout.json).
--
-- A requirement is a list of groups; every group must be met. A group is met when the
-- highest BASE value among its skills reaches `value` (Fortify effects do not count).

local G = {
    oneHanded = { 'longblade', 'axe', 'bluntweapon' },
    twoHanded = { 'longblade', 'axe', 'bluntweapon', 'spear' },
    anyWeapon = { 'longblade', 'axe', 'bluntweapon', 'spear', 'shortblade', 'marksman', 'handtohand' },
    warrior = { 'longblade', 'axe', 'bluntweapon', 'spear', 'block', 'heavyarmor', 'mediumarmor', 'athletics' },
    heavyOrMedium = { 'heavyarmor', 'mediumarmor' },
    schools = { 'destruction', 'alteration', 'conjuration', 'illusion', 'mysticism', 'restoration' },
    offensive = { 'destruction', 'illusion', 'conjuration' },
    protective = { 'alteration', 'restoration', 'mysticism' },
    rogue = { 'shortblade', 'marksman', 'handtohand', 'lightarmor', 'sneak', 'acrobatics', 'security' },
    shortOrMarks = { 'shortblade', 'marksman' },
    artisan = { 'armorer', 'alchemy', 'enchant', 'mercantile', 'speechcraft' },
    crafting = { 'armorer', 'alchemy', 'enchant' },
}

local function req(skills, value, label)
    return { skills = skills, value = value, label = label }
end

-- label: how the group is named in the tooltip ("Block", "One-handed weapon"...)
local function one(skill, value) return req({ skill }, value) end

--- A perk with N ranks that all scale the same effect.
local function scaled(def)
    local ranks = {}
    for i, v in ipairs(def.values) do
        local groups = {}
        for _, g in ipairs(def.req) do
            groups[#groups + 1] = req(g.skills, g.values[i], g.label)
        end
        ranks[i] = { req = groups, text = string.format(def.text, v) }
    end
    def.ranks = ranks
    def.values = nil
    def.req = nil
    def.text = nil
    return def
end

local perks = {
    -- ===================== Warrior =====================
    veteran = {
        tree = 'warrior', name = 'Veteran', icon = { attribute = 'endurance' },
        ranks = {
            { req = {}, text = '+15 maximum Fatigue.' },
            { req = { req(G.warrior, 25, 'Any Warrior skill') }, text = '-5% physical damage taken.' },
        },
    },
    oneHanded = scaled {
        tree = 'warrior', name = 'One-Handed', icon = { skill = 'longblade' },
        values = { 5, 10, 15 },
        req = { { skills = G.oneHanded, values = { 25, 50, 75 }, label = 'One-handed weapon' } },
        text = '+%d%% damage with one-handed weapons (Long Blade, Axe, Blunt).',
    },
    shieldbearer = {
        tree = 'warrior', name = 'Shieldbearer', icon = { skill = 'block' },
        ranks = { { req = { one('block', 25) }, text = '+10 Block.' } },
    },
    armorTraining = scaled {
        tree = 'warrior', name = 'Armor Training', icon = { skill = 'heavyarmor' },
        values = { 4, 8, 12 },
        req = { { skills = G.heavyOrMedium, values = { 25, 50, 75 }, label = 'Heavy or Medium Armor' } },
        text = 'In medium or heavy armor: -%d%% physical damage taken.',
    },
    twoHanded = scaled {
        tree = 'warrior', name = 'Two-Handed', icon = { skill = 'axe' },
        values = { 5, 10, 15 },
        req = { { skills = G.twoHanded, values = { 25, 50, 75 }, label = 'Two-handed weapon' } },
        text = '+%d%% damage with two-handed weapons.',
    },
    riposte = {
        tree = 'warrior', name = 'Riposte', icon = { effect = 'fortifyattack' },
        ranks = { {
            req = { one('block', 50), req(G.oneHanded, 50, 'One-handed weapon') },
            text = 'After you block, your next one-handed hit within 3 seconds deals +25% damage.',
        } },
    },
    bulwark = {
        tree = 'warrior', name = 'Bulwark', icon = { effect = 'shield' },
        ranks = { {
            req = { one('block', 50), req(G.heavyOrMedium, 50, 'Heavy or Medium Armor') },
            text = 'With a shield and medium or heavy armor: 50% less chance to be knocked down '
                .. 'and -15% damage from projectiles.',
        } },
    },
    juggernaut = {
        tree = 'warrior', name = 'Juggernaut', icon = { effect = 'paralyze' },
        ranks = { {
            req = { req(G.twoHanded, 50, 'Two-handed weapon'), one('heavyarmor', 50) },
            text = 'In heavy armor, full-strength two-handed hits have a 15% chance to knock the target down.',
        } },
    },
    relentless = {
        tree = 'warrior', name = 'Relentless', icon = { effect = 'frenzyhumanoid' },
        ranks = { {
            req = { req(G.anyWeapon, 70, 'Any weapon') },
            text = 'Each consecutive hit on the same target deals +5% damage, up to +15%. '
                .. 'Resets on a miss or when you switch targets.',
        } },
    },

    -- ===================== Mage =====================
    arcaneTraining = {
        tree = 'mage', name = 'Arcane Training', icon = { attribute = 'intelligence' },
        ranks = {
            { req = {}, text = '+20 maximum Magicka.' },
            { req = { req(G.schools, 25, 'Any school of magic') }, text = '+5 to all six schools of magic.' },
        },
    },
    summoner = scaled {
        tree = 'mage', name = 'Summoner', icon = { skill = 'conjuration' },
        values = { 25, 50, 75 },
        req = { { skills = { 'conjuration' }, values = { 25, 50, 75 } } },
        text = 'Your summons and bound weapons last +%d%% longer.',
    },
    mesmer = {
        tree = 'mage', name = 'Mesmer', icon = { skill = 'illusion' },
        ranks = { { req = { one('illusion', 25) }, text = 'Your Illusion effects on others last 25% longer.' } },
    },
    ruin = scaled {
        tree = 'mage', name = 'Ruin', icon = { skill = 'destruction' },
        values = { 5, 10, 15 },
        req = { { skills = { 'destruction' }, values = { 25, 50, 75 } } },
        text = '+%d%% magnitude on your Destruction spells.',
    },
    spellpierce = {
        tree = 'mage', name = 'Spellpierce', icon = { effect = 'dispel' },
        ranks = { {
            req = { req(G.offensive, 70, 'Destruction, Illusion or Conjuration') },
            text = 'Your hostile spells cannot be reflected or absorbed.',
        } },
    },
    mender = scaled {
        tree = 'mage', name = 'Mender', icon = { skill = 'restoration' },
        values = { 5, 10, 15 },
        req = { { skills = { 'restoration' }, values = { 25, 50, 75 } } },
        text = '+%d%% magnitude on your Restoration spells.',
    },
    warding = {
        tree = 'mage', name = 'Warding', icon = { skill = 'alteration' },
        ranks = { { req = { one('alteration', 25) }, text = '+25% magnitude on your Shield and elemental shield spells.' } },
    },
    mysticWard = {
        tree = 'mage', name = 'Mystic Ward', icon = { skill = 'mysticism' },
        ranks = { { req = { one('mysticism', 25) }, text = '+25% magnitude on your Reflect and Spell Absorption spells (never past 90 in total).' } },
    },
    mageArmor = {
        tree = 'mage', name = 'Mage Armor', icon = { skill = 'unarmored' },
        ranks = { {
            req = { one('unarmored', 50), req(G.protective, 50, 'Alteration, Restoration or Mysticism') },
            text = 'Without armor or shield: -15% physical damage and -15% harmful spell magnitude taken.',
        } },
    },

    -- ===================== Rogue =====================
    cunning = {
        tree = 'rogue', name = 'Cunning', icon = { attribute = 'agility' },
        ranks = {
            { req = {}, text = 'Evasion: 5% chance to dodge melee hits and arrows.' },
            { req = { req(G.rogue, 40, 'Any Rogue skill') }, text = 'Second Wind: each dodge restores 10 Fatigue.' },
        },
    },
    vanish = scaled {
        tree = 'rogue', name = 'Vanish', icon = { skill = 'sneak' },
        values = { 20, 35, 50 },
        req = { { skills = { 'sneak' }, values = { 25, 50, 75 } } },
        text = 'Killing an enemy that was not in combat grants %d%% Chameleon for 5 seconds.',
    },
    locksmith = {
        tree = 'rogue', name = 'Locksmith', icon = { skill = 'security' },
        ranks = { { req = { one('security', 25) }, text = '+15 Security.' } },
    },
    weakSpot = {
        tree = 'rogue', name = 'Weak Spot', icon = { effect = 'disintegratearmor' },
        ranks = { {
            req = { req(G.shortOrMarks, 50, 'Short Blade or Marksman') },
            text = 'Short blade and ranged hits have a 15% chance to ignore the target\'s armor.',
        } },
    },
    precision = scaled {
        tree = 'rogue', name = 'Precision', icon = { skill = 'shortblade' },
        values = { 5, 10, 15 },
        req = { { skills = G.shortOrMarks, values = { 25, 50, 75 }, label = 'Short Blade or Marksman' } },
        text = '+%d%% damage with short blades and ranged weapons.',
    },
    finishingBlow = {
        tree = 'rogue', name = 'Finishing Blow', icon = { skill = 'marksman' },
        ranks = { {
            req = { req(G.shortOrMarks, 70, 'Short Blade or Marksman') },
            text = 'Targets below 25% health take +50% damage from your short blades and ranged weapons.',
        } },
    },
    brawler = {
        tree = 'rogue', name = 'Brawler', icon = { skill = 'handtohand' },
        ranks = { { req = { one('handtohand', 25) }, text = 'Full-strength punches have a 20% chance to knock the target down.' } },
    },
    lightArmor = scaled {
        tree = 'rogue', name = 'Light Armor', icon = { skill = 'lightarmor' },
        values = { 4, 8, 12 },
        req = { { skills = { 'lightarmor' }, values = { 25, 50, 75 } } },
        text = 'In light armor: -%d%% physical damage taken.',
    },
    deathFromAbove = {
        tree = 'rogue', name = 'Death from Above', icon = { skill = 'acrobatics' },
        ranks = { { req = { one('acrobatics', 30) }, text = 'Hits you make while airborne deal +25% damage.' } },
    },

    -- ===================== Artisan =====================
    artisansTouch = {
        tree = 'artisan', name = 'Artisan\'s Touch', icon = { attribute = 'personality' },
        ranks = {
            { req = {}, text = '+5 Armorer, Alchemy, Enchant, Mercantile and Speechcraft.' },
            { req = { req(G.artisan, 25, 'Any Artisan skill') }, text = 'These five skills improve 10% faster.' },
        },
    },
    potentDraughts = scaled {
        tree = 'artisan', name = 'Potent Draughts', icon = { skill = 'alchemy' },
        values = { 10, 20, 30 },
        req = { { skills = { 'alchemy' }, values = { 25, 50, 75 } } },
        text = 'Beneficial potion effects you drink last +%d%% longer (Restore effects excluded).',
    },
    purity = {
        tree = 'artisan', name = 'Purity', icon = { effect = 'curepoison' },
        ranks = { {
            req = { one('alchemy', 50) },
            text = 'Harmful effects of ingredients and potions you consume are 50% weaker.',
        } },
    },
    silverTongue = scaled {
        tree = 'artisan', name = 'Silver Tongue', icon = { skill = 'speechcraft' },
        values = { 2, 4, 6 },
        req = { { skills = { 'speechcraft' }, values = { 25, 50, 75 } } },
        text = 'Each successful persuasion grants +%d extra disposition.',
    },
    tempered = {
        tree = 'artisan', name = 'Tempered', icon = { skill = 'armorer' },
        ranks = { {
            req = { one('armorer', 25) },
            text = 'Weapon above 90% condition: +10% damage. Armor above 90% condition: -5% damage taken.',
        } },
    },
    haggler = {
        tree = 'artisan', name = 'Haggler', icon = { skill = 'mercantile' },
        ranks = { { req = { one('mercantile', 25) }, text = '+15 Mercantile.' } },
    },
    empowered = scaled {
        tree = 'artisan', name = 'Empowered', icon = { skill = 'enchant' },
        values = { 5, 10, 15 },
        req = { { skills = { 'enchant' }, values = { 25, 50, 75 } } },
        text = 'Effects of your enchanted items (cast and on strike) are +%d%% stronger.',
    },
    soulFeeder = {
        tree = 'artisan', name = 'Soul Feeder', icon = { effect = 'soultrap' },
        ranks = { {
            req = { one('enchant', 50) },
            text = 'Hits with an enchanted weapon have a 10% chance to restore 5% of its charge.',
        } },
    },
    masterArtisan = {
        tree = 'artisan', name = 'Master Artisan', icon = { effect = 'feather' },
        ranks = { {
            req = { one('mercantile', 50), req(G.crafting, 50, 'Armorer, Alchemy or Enchant') },
            text = '+50 carry capacity (a permanent Feather ability).',
        } },
    },
}

for id, p in pairs(perks) do
    p.id = id
end

return {
    perks = perks,
    groups = G,
    treeNames = { warrior = 'Warrior', mage = 'Mage', rogue = 'Rogue', artisan = 'Artisan' },
    treeOrder = { 'warrior', 'mage', 'rogue', 'artisan' },
}
