-- Perk ranks, points and the rules for buying and refunding them.
-- Pure logic: no UI here. The player script owns one instance.

local player = require('openmw.self')
local types = require('openmw.types')

local Data = require('scripts.SimplePerks.perks')
local Layout = require('scripts.SimplePerks.layout')

local perks = Data.perks

-- parents[id] = list of perks that unlock id (any one of them is enough); roots have none
local parents, children, roots, treeOf = {}, {}, {}, {}
for _, tree in ipairs(Layout.trees) do
    roots[tree.root] = true
    for _, id in ipairs(tree.order) do
        assert(perks[id], 'layout names a perk that perks.lua does not define: ' .. id)
        parents[id] = parents[id] or {}
        children[id] = children[id] or {}
        treeOf[id] = tree.id
    end
    for _, e in ipairs(tree.edges) do
        table.insert(parents[e[2]], e[1])
        table.insert(children[e[1]], e[2])
    end
end
for id in pairs(perks) do
    assert(treeOf[id], 'perk missing from the layout: ' .. id)
end

local State = {}
State.__index = State

function State.new()
    return setmetatable({ confirmed = {}, pending = {} }, State)
end

function State:rank(id)
    return (self.confirmed[id] or 0) + (self.pending[id] or 0)
end

function State:confirmedRank(id)
    return self.confirmed[id] or 0
end

function State:pendingRank(id)
    return self.pending[id] or 0
end

function State:maxRank(id)
    return #perks[id].ranks
end

local function sum(t)
    local n = 0
    for _, v in pairs(t) do n = n + v end
    return n
end

function State.level()
    return types.Actor.stats.level(player).current
end

--- One point per level after the first.
function State.totalPoints()
    return math.max(0, State.level() - 1)
end

function State:spent()
    return sum(self.confirmed)
end

function State:pendingCount()
    return sum(self.pending)
end

--- Never negative: a save can hold more ranks than the current level pays for (a level lost
-- to skill decay, or perk costs changed by an update). Those ranks stay; new ones wait.
function State:freePoints()
    return math.max(0, State.totalPoints() - self:spent() - self:pendingCount())
end

function State:spentInTree(treeId)
    local n = 0
    for id, r in pairs(self.confirmed) do
        if treeOf[id] == treeId then n = n + r end
    end
    for id, r in pairs(self.pending) do
        if treeOf[id] == treeId then n = n + r end
    end
    return n
end

function State.treePoints(treeId)
    local n = 0
    for id, p in pairs(perks) do
        if treeOf[id] == treeId then n = n + #p.ranks end
    end
    return n
end

--- Base skill without the Fortify Skill of abilities: in OpenMW those raise the base value
-- (perk abilities, birthsigns...), and perks must not unlock each other that way.
function State.baseSkill(skillId)
    local base = types.NPC.stats.skills[skillId](player).base
    for _, spell in pairs(types.Actor.activeSpells(player)) do
        if spell.affectsBaseValues then
            for i = 1, #spell.effects do
                local e = spell.effects[i]
                if e.id == 'fortifyskill' and e.affectedSkill == skillId then
                    base = base - (e.magnitudeThisFrame or 0)
                end
            end
        end
    end
    return base
end

--- Best base value among the group's skills, and which skill it is.
function State.groupValue(group)
    local best, bestId = -1, nil
    for _, s in ipairs(group.skills) do
        local v = State.baseSkill(s)
        if v > best then best, bestId = v, s end
    end
    return best, bestId
end

--- Requirements of a given rank (1-based): list of { group, value, met }.
function State.rankRequirements(id, rank)
    local r = perks[id].ranks[rank]
    local out = {}
    if not r then return out end
    for _, g in ipairs(r.req) do
        local v = State.groupValue(g)
        out[#out + 1] = { group = g, current = v, met = v >= g.value }
    end
    return out
end

function State.requirementsMet(id, rank)
    for _, r in ipairs(State.rankRequirements(id, rank)) do
        if not r.met then return false end
    end
    return true
end

--- True when the perk is reachable: a root, or one of its parents has at least one rank.
function State:pathOpen(id)
    if roots[id] then return true end
    for _, p in ipairs(parents[id]) do
        if self:rank(p) > 0 then return true end
    end
    return false
end

--- Can the player mark one more (pending) rank? Returns ok, reason.
function State:canAdd(id)
    local r = self:rank(id)
    if r >= self:maxRank(id) then return false, 'max' end
    if types.NPC.isWerewolf(player) then return false, 'werewolf' end
    if not self:pathOpen(id) then return false, 'path' end
    if not State.requirementsMet(id, r + 1) then return false, 'skill' end
    if self:freePoints() <= 0 then return false, 'points' end
    return true
end

function State:add(id)
    local ok, why = self:canAdd(id)
    if not ok then return false, why end
    self.pending[id] = (self.pending[id] or 0) + 1
    return true
end

--- A child would lose its only open path if `id` dropped to zero ranks.
local function orphansChild(st, id)
    for _, c in ipairs(children[id]) do
        if st:rank(c) > 0 then
            local other = false
            for _, p in ipairs(parents[c]) do
                if p ~= id and st:rank(p) > 0 then other = true end
            end
            if not other then return c end
        end
    end
    return nil
end

--- Can one pending rank be removed? Confirmed ranks only go away through a reset.
function State:canRemove(id)
    if (self.pending[id] or 0) <= 0 then return false, 'none' end
    if self:rank(id) == 1 then
        local c = orphansChild(self, id)
        if c then return false, 'child', c end
    end
    return true
end

function State:remove(id)
    local ok, why, extra = self:canRemove(id)
    if not ok then return false, why, extra end
    self.pending[id] = self.pending[id] - 1
    if self.pending[id] == 0 then self.pending[id] = nil end
    return true
end

function State:confirm()
    for id, r in pairs(self.pending) do
        self.confirmed[id] = (self.confirmed[id] or 0) + r
    end
    self.pending = {}
end

function State:discard()
    self.pending = {}
end

function State:reset()
    self.confirmed = {}
    self.pending = {}
end

--- Keep only valid saved data (perks renamed or removed in a later version are dropped).
function State:load(saved)
    self.confirmed, self.pending = {}, {}
    if type(saved) ~= 'table' or type(saved.ranks) ~= 'table' then return end
    for id, r in pairs(saved.ranks) do
        if perks[id] and type(r) == 'number' and r > 0 then
            self.confirmed[id] = math.min(math.floor(r), #perks[id].ranks)
        end
    end
end

function State:save()
    local ranks = {}
    for id, r in pairs(self.confirmed) do ranks[id] = r end
    return { version = 1, ranks = ranks }
end

State.perks = perks
State.parents = parents
State.children = children
State.roots = roots
State.treeOf = treeOf

return State
