-- The perk screen: the four trees around a hub, a small side panel and tooltips.
--
-- The lines are part of the background image; perks are widgets placed over its sockets using
-- the positions from layout.lua, so both always line up.

local ui = require('openmw.ui')
local util = require('openmw.util')
local async = require('openmw.async')
local core = require('openmw.core')
local ambient = require('openmw.ambient')
local I = require('openmw.interfaces')

local Data = require('scripts.SimplePerks.perks')
local Layout = require('scripts.SimplePerks.layout')
local State = require('scripts.SimplePerks.state')

local v2 = util.vector2
local rgb = util.color.rgb

local TEX = 'textures/SimplePerks/'

local C = {
    text = rgb(0.792, 0.647, 0.376),   -- Morrowind normal text
    header = rgb(0.875, 0.788, 0.624),
    bright = rgb(1.0, 0.88, 0.55),
    dim = rgb(0.45, 0.4, 0.33),
    dark = rgb(0.2, 0.17, 0.13),
    green = rgb(0.45, 0.85, 0.4),
    red = rgb(0.85, 0.35, 0.3),
    white = rgb(1, 1, 1),
    black = rgb(0, 0, 0),
}

local PANEL_W = 220
local GAP = 16

local textures = {}
local function tex(path, offset, size)
    local key = path .. (offset and (offset.x .. ',' .. offset.y .. ',' .. size.x) or '')
    if not textures[key] then
        textures[key] = ui.texture { path = path, offset = offset, size = size }
    end
    return textures[key]
end


local function iconPath(icon)
    local ok, path = pcall(function()
        if icon.skill then return core.stats.Skill.record(icon.skill).icon end
        if icon.attribute then return core.stats.Attribute.record(icon.attribute).icon end
        if icon.effect then return core.magic.effects.records[icon.effect].icon end
    end)
    if ok and path and path ~= '' then return path end
    return nil
end

local function layerSize()
    local i = ui.layers.indexOf('Windows')
    if i then return ui.layers[i].size end
    return ui.screenSize()
end

local function skillName(id)
    local ok, name = pcall(function() return core.stats.Skill.record(id).name end)
    return ok and name or id
end

local function groupLabel(g)
    if g.label then return g.label end
    local names = {}
    for _, s in ipairs(g.skills) do names[#names + 1] = skillName(s) end
    return table.concat(names, ' or ')
end

-- ---------------------------------------------------------------- tooltip

local function perkTooltip(st, id)
    local p = State.perks[id]
    local rank, max = st:rank(id), st:maxRank(id)
    local items = {}
    local function add(text, color, kind)
        items[#items + 1] = { type = kind or 'paragraph', text = text, color = color, width = 340, align = ui.ALIGNMENT.Start }
    end
    local status = string.format('%s  -  Rank %d/%d', Data.treeNames[p.tree], rank, max)
    if st:pendingRank(id) > 0 then
        status = status .. string.format('  (%d pending)', st:pendingRank(id))
    end
    items[#items + 1] = { type = 'header', title = p.name, subtitle = status, image = iconPath(p.icon), width = 300 }
    items[#items + 1] = { type = 'gap' }
    for i, r in ipairs(p.ranks) do
        local color = i <= rank and C.bright or (i == rank + 1 and C.white or C.dim)
        local prefix = max > 1 and string.format('Rank %d: ', i) or ''
        add(prefix .. r.text, color)
    end
    if rank < max then
        local reqs = State.rankRequirements(id, rank + 1)
        local needsPerk = rank == 0 and not State.roots[id]
        if #reqs > 0 or needsPerk then
            items[#items + 1] = { type = 'gap' }
            add(max > 1 and string.format('Rank %d requirements:', rank + 1) or 'Requirements:', C.header, 'text')
            if needsPerk then
                local names = {}
                for _, par in ipairs(State.parents[id]) do names[#names + 1] = State.perks[par].name end
                add('  ' .. table.concat(names, ' or '), st:pathOpen(id) and C.green or C.red)
            end
            for _, r in ipairs(reqs) do
                add(string.format('  %s %d (you have %d)', groupLabel(r.group), r.group.value, r.current),
                    r.met and C.green or C.red)
            end
        end
    end
    local kids = State.children[id]
    if #kids > 0 then
        local names = {}
        for _, c in ipairs(kids) do names[#names + 1] = State.perks[c].name end
        add('Unlocks: ' .. table.concat(names, ', '), C.text)
    end
    return { recipe = { items = items } }
end

local function hubTooltip(st)
    local items = {
        { type = 'header', title = 'Perk points' },
        { type = 'text', text = string.format('Level %d', State.level()) },
        { type = 'text', text = string.format('Free points: %d', st:freePoints()) },
    }
    if st:pendingCount() > 0 then
        items[#items + 1] = { type = 'text', text = string.format('Pending: %d', st:pendingCount()), color = C.green }
    end
    return { recipe = { items = items } }
end

local function setTooltip(tip, alive)
    if I.UTKTooltips then
        I.UTKTooltips.setTooltip(tip, alive and { isAlive = alive } or nil)
    end
end

-- ---------------------------------------------------------------- screen

local Screen = {}
Screen.__index = Screen

--- callbacks: onChanged() after a confirm, onClose() for the Close button
function Screen.new(st, callbacks)
    local s = setmetatable({ st = st, cb = callbacks or {}, element = nil }, Screen)
    return s
end

function Screen:isOpen()
    return self.element ~= nil
end

function Screen:message(text)
    ui.showMessage(text)
end

function Screen:geometry()
    local S = layerSize()
    local side = math.floor(math.min(S.y * 0.94, S.x - PANEL_W - GAP - 24))
    local totalW = side + GAP + PANEL_W
    local x0 = math.floor((S.x - totalW) / 2)
    local y0 = math.floor((S.y - side) / 2)
    return { S = S, side = side, square = v2(x0, y0), panel = v2(x0 + side + GAP, y0) }
end

-- ---------------------------------------------------------------- input handlers

function Screen:tryAdd(id)
    local ok, why = self.st:add(id)
    if ok then
        ambient.playSound('menu click', { scale = false })
    else
        local p = State.perks[id]
        if why == 'max' then
            self:message(p.name .. ' is already at its highest rank.')
        elseif why == 'path' then
            local names = {}
            for _, par in ipairs(State.parents[id]) do names[#names + 1] = State.perks[par].name end
            self:message(p.name .. ' requires a rank in ' .. table.concat(names, ' or ') .. '.')
        elseif why == 'skill' then
            self:message('Your skills are too low for ' .. p.name .. '.')
        elseif why == 'points' then
            self:message('No free perk points.')
        elseif why == 'werewolf' then
            self:message('Perks cannot be chosen in werewolf form.')
        end
    end
    self:refresh()
end

function Screen:tryRemove(id)
    local ok, why, extra = self.st:remove(id)
    if ok then
        ambient.playSound('menu click', { scale = false })
    elseif why == 'child' then
        self:message('Remove the pending rank in ' .. State.perks[extra].name .. ' first.')
    end
    self:refresh()
end

function Screen:confirm()
    if self.st:pendingCount() == 0 then
        self:message('Nothing to confirm.')
        return
    end
    self.st:confirm()
    ambient.playSound('skillraise', { scale = false })
    if self.cb.onChanged then self.cb.onChanged() end
    self:refresh()
end

function Screen:undo()
    if self.st:pendingCount() > 0 then
        self.st:discard()
        self:refresh()
    end
end

function Screen:onKey(key)
    local input = require('openmw.input')
    local code = key.code
    if code == input.KEY.Enter or code == input.KEY.NP_Enter then
        self:confirm()
    elseif code == input.KEY.Backspace then
        self:undo()
    end
end

-- ---------------------------------------------------------------- layout builders

local function textLayout(text, size, color, props)
    local p = {
        text = text,
        textSize = size,
        textColor = color,
        textShadow = true,
        textShadowColor = C.black,
    }
    for k, v in pairs(props or {}) do p[k] = v end
    return { type = ui.TYPE.Text, props = p }
end

--- Visual state of a perk node.
function Screen:nodeStyle(id)
    local st = self.st
    local rank, max = st:rank(id), st:maxRank(id)
    local canAdd, why = st:canAdd(id)
    local s = { iconAlpha = 1, ringColor = C.text, ringAlpha = 1, glow = nil, lock = false, shade = 0 }
    if not st:pathOpen(id) and rank == 0 then
        s.iconAlpha, s.ringColor, s.shade = 0.3, C.dark, 0.55
    elseif rank == 0 then
        if canAdd then
            s.iconAlpha, s.ringColor, s.glow = 0.85, C.bright, C.bright
        else
            s.iconAlpha, s.ringColor, s.shade = 0.5, C.dim, 0.35
            s.lock = (why == 'skill')
        end
    elseif rank < max then
        s.ringColor = C.text
        if canAdd then s.glow = C.bright end
        if why == 'skill' then s.lock = true end
    else
        s.ringColor, s.glow = C.bright, C.header
    end
    if st:pendingRank(id) > 0 then
        s.ringColor = C.green
    end
    return s
end

function Screen:nodeLayout(id, center, radius)
    local st = self.st
    local p = State.perks[id]
    local style = self:nodeStyle(id)
    local d = math.floor(radius * 2 + 0.5)
    local content = {}
    if style.glow then
        local gs = math.floor(d * 1.6)
        content[#content + 1] = {
            type = ui.TYPE.Image,
            props = {
                resource = tex(TEX .. 'glow.png'), size = v2(gs, gs),
                position = center, anchor = v2(0.5, 0.5),
                color = style.glow, alpha = 0.85,
            },
        }
    end
    -- dark socket behind the icon, the size of the ring's hole
    content[#content + 1] = {
        type = ui.TYPE.Image,
        props = {
            resource = tex(TEX .. 'disc.png'), size = v2(math.floor(d * 0.8), math.floor(d * 0.8)),
            position = center, anchor = v2(0.5, 0.5),
            color = C.black, alpha = 0.85,
        },
    }
    local icon = iconPath(p.icon)
    if icon then
        -- the square icon's corners fall in the middle of the ring's band, which hides them
        local is = math.floor(d * 0.62)
        content[#content + 1] = {
            type = ui.TYPE.Image,
            props = {
                resource = tex(icon), size = v2(is, is),
                position = center, anchor = v2(0.5, 0.5),
                alpha = style.iconAlpha,
            },
        }
    end
    if style.shade > 0 then
        local ss = math.floor(d * 0.8)
        content[#content + 1] = {
            type = ui.TYPE.Image,
            props = {
                resource = tex(TEX .. 'disc.png'), size = v2(ss, ss),
                position = center, anchor = v2(0.5, 0.5),
                color = C.black, alpha = style.shade,
            },
        }
    end
    content[#content + 1] = {
        type = ui.TYPE.Image,
        props = {
            resource = tex(TEX .. 'ring.png'), size = v2(d, d),
            position = center, anchor = v2(0.5, 0.5),
            color = style.ringColor, alpha = style.ringAlpha,
        },
    }
    -- the lock sits on the ring's lower right edge, over it
    if style.lock then
        local ls = math.max(10, math.floor(d * 0.36))
        content[#content + 1] = {
            type = ui.TYPE.Image,
            props = {
                resource = tex(TEX .. 'lock.png'), size = v2(ls, ls),
                position = center + v2(radius * 0.62, radius * 0.62), anchor = v2(0.5, 0.5),
                color = C.text,
            },
        }
    end
    -- an invisible square over the whole socket is the top widget: it receives the mouse
    content[#content + 1] = {
        type = ui.TYPE.Widget,
        props = { size = v2(d, d), position = center, anchor = v2(0.5, 0.5) },
        events = {
            focusGain = async:callback(function()
                setTooltip(perkTooltip(st, id), function() return self.element ~= nil end)
            end),
            focusLoss = async:callback(function() setTooltip(nil) end),
            mousePress = async:callback(function(e)
                if e.button == 1 then
                    self:tryAdd(id)
                elseif e.button == 3 then
                    self:tryRemove(id)
                end
                -- keep the tooltip in step with the new rank
                setTooltip(perkTooltip(st, id), function() return self.element ~= nil end)
            end),
        },
    }
    -- rank pips under the socket
    local max = st:maxRank(id)
    if max > 1 then
        local ps = math.max(6, math.floor(radius * 0.42))
        local total = max * ps + (max - 1) * 2
        local x = center.x - total / 2 + ps / 2
        local y = center.y + radius + ps / 2 + 2
        for i = 1, max do
            local color
            if i <= st:confirmedRank(id) then
                color = C.bright
            elseif i <= st:rank(id) then
                color = C.green
            else
                color = C.dark
            end
            content[#content + 1] = {
                type = ui.TYPE.Image,
                props = {
                    resource = tex(TEX .. 'pip.png'), size = v2(ps, ps),
                    position = v2(x + (i - 1) * (ps + 2), y), anchor = v2(0.5, 0.5),
                    color = color,
                },
            }
        end
    end
    return content
end

function Screen:squareLayout(g)
    local k = g.side / Layout.canvas
    local content = {}
    local function toScreen(x, y)
        return v2(x * k, y * k)
    end
    content[#content + 1] = {
        type = ui.TYPE.Image,
        props = {
            resource = tex(TEX .. 'background.png'),
            size = v2(g.side, g.side),
        },
    }
    for _, t in ipairs(Layout.trees) do
        for _, id in ipairs(t.order) do
            local n = t.nodes[id]
            local r = (id == t.root and Layout.rootRadius or Layout.nodeRadius) * k
            for _, c in ipairs(self:nodeLayout(id, toScreen(n.x, n.y), r)) do
                content[#content + 1] = c
            end
        end
        local spent, total = self.st:spentInTree(t.id), State.treePoints(t.id)
        content[#content + 1] = textLayout(string.format('%s  %d/%d', t.name, spent, total), 18, C.header, {
            position = toScreen(t.title.x, t.title.y), anchor = v2(0.5, 0.5),
            autoSize = true,
        })
    end
    do
        -- free points over the hub
        local hub = toScreen(Layout.hub.x, Layout.hub.y)
        local hs = math.floor(Layout.hub.r * 2 * k)
        local free = self.st:freePoints()
        content[#content + 1] = textLayout(tostring(free), math.max(20, math.floor(34 * k)),
            free > 0 and C.bright or C.text, {
                position = hub, anchor = v2(0.5, 0.5), autoSize = true,
            })
        content[#content + 1] = {
            type = ui.TYPE.Widget,
            props = { position = hub, anchor = v2(0.5, 0.5), size = v2(hs, hs) },
            events = {
                focusGain = async:callback(function()
                    setTooltip(hubTooltip(self.st), function() return self.element ~= nil end)
                end),
                focusLoss = async:callback(function() setTooltip(nil) end),
            },
        }
    end
    return {
        type = ui.TYPE.Widget,
        props = { position = g.square, size = v2(g.side, g.side) },
        content = ui.content(content),
    }
end

function Screen:button(text, onClick, width)
    local btn = I.UIToolkit.Components.textButton {
        name = text, text = text, width = width,
        onClick = function() onClick() end,
    }
    -- buttons are Elements of their own: remember them to destroy them on the next rebuild
    self.newButtons[#self.newButtons + 1] = btn.element
    return btn.element
end

function Screen:panelLayout(g)
    local st = self.st
    local w = PANEL_W - 24
    local rows = {}
    -- the panel grows with its content; heights are generous so nothing is ever cut off
    local height = 0
    local function gap(h)
        rows[#rows + 1] = { type = ui.TYPE.Widget, props = { size = v2(w, h) } }
        height = height + h
    end
    local function line(text, color, size)
        size = size or 16
        rows[#rows + 1] = textLayout(text, size, color or C.text, { autoSize = true })
        height = height + math.ceil(size * 1.4)
    end
    local function button(text, fn)
        rows[#rows + 1] = self:button(text, fn, w)
        height = height + 34
    end
    line('Perks', C.header, 22)
    gap(8)
    local free = st:freePoints()
    line(string.format('Free points: %d', free), free > 0 and C.bright or C.text)
    if st:pendingCount() > 0 then
        line(string.format('Pending: %d', st:pendingCount()), C.green)
        gap(10)
        button('Confirm', function() self:confirm() end)
        gap(4)
        button('Undo', function() self:undo() end)
    end
    gap(10)
    button('Close', function() if self.cb.onClose then self.cb.onClose() end end)
    return {
        template = I.MWUI.templates.boxSolid,
        props = { position = g.panel },
        content = ui.content {
            {
                type = ui.TYPE.Widget,
                props = { size = v2(PANEL_W, height + 24) },
                content = ui.content {
                    {
                        type = ui.TYPE.Flex,
                        props = { position = v2(12, 12), size = v2(w, height) },
                        content = ui.content(rows),
                    },
                },
            },
        },
    }
end

function Screen:layout()
    local g = self:geometry()
    self.newButtons = {}
    return {
        layer = 'Windows',
        type = ui.TYPE.Widget,
        props = { size = g.S },
        content = ui.content {
            {
                -- darken the world behind the screen
                type = ui.TYPE.Image,
                props = { resource = tex(TEX .. 'white.png'), size = g.S, color = C.black, alpha = 0.55 },
            },
            self:squareLayout(g),
            self:panelLayout(g),
        },
    }
end

-- UI Toolkit may still have an update queued for a button (it queues one right before
-- calling onClick), so its own queue destroys them safely on the next frame.
local function destroyAll(list)
    for _, el in ipairs(list or {}) do
        I.UIToolkit.queueDestroy(el)
    end
end

function Screen:rebuild()
    if self.element then
        self.element:destroy()
        self.element = nil
    end
    local old = self.buttons
    self.element = ui.create(self:layout())
    self.buttons = self.newButtons
    destroyAll(old)
end

function Screen:refresh()
    if not self.element then return end
    local old = self.buttons
    self.element.layout = self:layout()
    self.element:update()
    self.buttons = self.newButtons
    destroyAll(old)
end

function Screen:open()
    if self.element then return end
    self:rebuild()
end

function Screen:close()
    setTooltip(nil)
    if self.element then
        self.element:destroy()
        self.element = nil
    end
    destroyAll(self.buttons)
    self.buttons = nil
end

return Screen
