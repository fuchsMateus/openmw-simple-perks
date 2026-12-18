-- Player script: owns the perk state, saves it, opens the screen and applies the effects.

local async = require('openmw.async')
local input = require('openmw.input')
local storage = require('openmw.storage')
local ui = require('openmw.ui')
local util = require('openmw.util')
local I = require('openmw.interfaces')

local State = require('scripts.SimplePerks.state')
local Screen = require('scripts.SimplePerks.screen')
local Effects = require('scripts.SimplePerks.effects')

local st = State.new()
local effects = Effects.new(st)
local screen
local lastLevel
local initialized = false

local statsDirty = false

--- Asks Stats Window Extender to redraw. A redraw recreates its window on top of everything,
-- so while the perk screen is open it waits until the screen closes.
local function refreshStatsWindow()
    if screen and screen:isOpen() then
        statsDirty = true
    elseif I.StatsWindow and I.StatsWindow.setDirty then
        statsDirty = false
        I.StatsWindow.setDirty()
    end
end

local function applyEffects()
    effects:apply()
    refreshStatsWindow()
end

local closeScreen

screen = Screen.new(st, {
    onChanged = applyEffects,
    -- Close goes back to the game
    onClose = function()
        I.UI.removeMode('Interface')
    end,
})

local function openScreen()
    if screen:isOpen() then return end
    I.UI.setMode('Interface', { windows = {} })
    screen:open()
end

closeScreen = function()
    if not screen:isOpen() then return end
    screen:close()
    if statsDirty then refreshStatsWindow() end
    if st:pendingCount() > 0 then
        ui.showMessage(string.format('You have %d unconfirmed perk rank(s).',
            st:pendingCount()))
    end
end

-- ---------------------------------------------------------------- hotkey

-- A native, rebindable trigger (Options > Scripts > Simple Perks). It opens the perk screen
-- from the game or from the inventory, and closes it back to the game.
local TRIGGER = 'SimplePerks_Open'
local BINDING_ID = 'SimplePerks_OpenBinding'

input.registerTrigger {
    key = TRIGGER,
    l10n = 'SimplePerks',
    name = 'OpenPerks',
    description = 'OpenPerksDescription',
}

I.Settings.registerPage {
    key = 'SimplePerks',
    l10n = 'SimplePerks',
    name = 'PageName',
    description = 'PageDescription',
}

I.Settings.registerGroup {
    key = 'SettingsSimplePerksControls',
    page = 'SimplePerks',
    l10n = 'SimplePerks',
    name = 'ControlsGroup',
    permanentStorage = true,
    settings = {
        {
            key = 'openPerks',
            renderer = 'inputBinding',
            name = 'OpenPerks',
            description = 'OpenPerksDescription',
            default = BINDING_ID,
            argument = { key = TRIGGER, type = 'trigger' },
        },
    },
}

--- Binds P the first time the mod runs. Only once: if the player later clears or changes the
-- binding in the options, it is left alone.
local function seedDefaultBinding()
    local own = storage.playerSection('SimplePerksOptions')
    if own:get('hotkeySeeded') then return end
    own:set('hotkeySeeded', true)
    local bindings = storage.playerSection('OMWInputBindings')
    if bindings:get(BINDING_ID) == nil then
        bindings:set(BINDING_ID, { device = 'keyboard', button = input.KEY.P, type = 'trigger', key = TRIGGER })
    end
end

input.registerTriggerHandler(TRIGGER, async:callback(function()
    if screen:isOpen() then
        I.UI.removeMode('Interface')
        return
    end
    -- only from the game itself or the inventory/stats menu, never from dialogue, barter...
    local mode = I.UI.getMode()
    if mode == nil or mode == 'Interface' then
        openScreen()
    end
end))

-- ---------------------------------------------------------------- stats window line

--- "Perks" line at the bottom of the left side of the character (stats) window, from the
-- Stats Window Extender API. Clicking it opens the perk screen. Returns false without it.
local function registerStatsWindowLine()
    local SW = I.StatsWindow
    if not SW or not SW.addBoxToPane or not SW.Constants then return false end
    local C = SW.Constants
    local box, section, line = 'SimplePerks_box', 'SimplePerks_section', 'SimplePerks_line'
    -- built once: the stats window compares the returned layout every frame to know if it changed
    local white = ui.texture { path = 'textures/SimplePerks/white.png' }
    local v2 = util.vector2
    local CENTER, FULL, ONE_X, ONE_Y = v2(0.5, 0.5), v2(1, 1), v2(1, 0), v2(0, 1)
    local BLACK = util.color.rgb(0, 0, 0)
    local cardLayout, cardFree
    if not SW.getBox(box) then
        SW.addBoxToPane(box, C.Panes.LEFT, { placement = { type = C.Placement.BOTTOM } })
    end
    if not SW.getSection(section) then
        SW.addSectionToBox(section, box, {})
    end
    if not SW.getLine(line) then
        SW.addLineToSection(line, section, {
            label = '',
            type = C.LineType.CUSTOM,
            -- a framed card the width of the column, so it reads as a button
            value = function()
                local free = st:freePoints()
                -- same table while nothing changes: the window redraws whenever the layout differs
                if cardLayout and cardFree == free then return cardLayout end
                cardFree = free
                local T = SW.Templates.STATS
                local MARGIN = 8
                -- inset frame: the full width of the row minus a margin on each side
                local function inset(props)
                    props.relativeSize = props.relativeSize or FULL
                    return props
                end
                local function edge(props)
                    props.resource = white
                    props.color = C.Colors.DEFAULT
                    return { type = ui.TYPE.Image, props = props }
                end
                local W = -2 * MARGIN
                cardLayout = {
                    type = ui.TYPE.Widget,
                    -- the row is a horizontal Flex: growing (and stretching) makes the card fill it
                    -- whatever the column width, so it stays centred
                    props = { size = v2(0, T.LINE_HEIGHT or 18) },
                    external = { grow = 1000, stretch = 1 },
                    content = ui.content {
                        { type = ui.TYPE.Image, props = inset { resource = white, position = v2(MARGIN, 0), size = v2(W, 0), color = BLACK, alpha = 0.45 } },
                        edge { position = v2(MARGIN, 0), relativeSize = ONE_X, size = v2(W, 1) },
                        edge { position = v2(MARGIN, 0), relativePosition = ONE_Y, anchor = ONE_Y, relativeSize = ONE_X, size = v2(W, 1) },
                        edge { position = v2(MARGIN, 0), relativeSize = ONE_Y, size = v2(1, 0) },
                        edge { position = v2(-MARGIN, 0), relativePosition = ONE_X, anchor = ONE_X, relativeSize = ONE_Y, size = v2(1, 0) },
                        {
                            type = ui.TYPE.Text,
                            props = {
                                text = free > 0 and string.format('Perks  (%d free)', free) or 'Perks',
                                textSize = T.TEXT_SIZE or 16,
                                textColor = free > 0 and C.Colors.POSITIVE or C.Colors.DEFAULT_LIGHT,
                                relativePosition = CENTER,
                                anchor = CENTER,
                                autoSize = true,
                            },
                        },
                    },
                }
                return cardLayout
            end,
            onClick = function() openScreen() end,
        })
    end
    return true
end

-- ---------------------------------------------------------------- inventory button (fallback)

local perkButton
local function registerInventoryButton()
    local IER = I.InventoryExtenderRedone
    if not IER or (IER.VERSION or 0) < 4 or not I.UIToolkit then
        print('[SimplePerks] Inventory Extender Redone (API 4) or UI Toolkit not found: no inventory button.')
        return
    end
    -- IER appends patches without checking ids: remove ours first so it is never added twice
    IER.unpatchMode(IER.Modes.Interface, 'SimplePerks_button')
    IER.patchMode(IER.Modes.Interface, {
        id = 'SimplePerks_button',
        roles = {
            Inventory = {
                infoBar = { add = { {
                    id = 'SimplePerks_button',
                    create = function()
                        if perkButton then I.UIToolkit.queueDestroy(perkButton.element) end
                        perkButton = I.UIToolkit.Components.textButton {
                            name = 'SimplePerks_open',
                            text = 'Perks',
                            onClick = function()
                                IER.hide(IER.Roles.Inventory)
                                openScreen()
                            end,
                        }
                        local shown
                        return function()
                            if not perkButton then return nil end
                            if IER.getDraggingObject() then return nil end
                            local free = st:freePoints()
                            local text = free > 0 and string.format('Perks (%d)', free) or 'Perks'
                            if text ~= shown then
                                shown = text
                                perkButton:setText(text)
                            end
                            return perkButton.element
                        end
                    end,
                    cleanup = function()
                        if not perkButton then return end
                        I.UIToolkit.queueDestroy(perkButton.element)
                        perkButton = nil
                    end,
                } } },
            },
        },
    })
end

-- ---------------------------------------------------------------- engine handlers

local function onFrame()
    if not initialized then
        initialized = true
        -- the stats window is the home of the Perks entry; the inventory button is only the
        -- fallback for setups without Stats Window Extender
        if not registerStatsWindowLine() then
            registerInventoryButton()
        end
        seedDefaultBinding()
        applyEffects()
        lastLevel = State.level()
    end
    local level = State.level()
    if lastLevel and level > lastLevel then
        ui.showMessage(string.format('New perk point. Free points: %d.', st:freePoints()))
        refreshStatsWindow()
    end
    lastLevel = level
    effects:onFrame()
end

local function onKeyPress(key)
    if screen:isOpen() then
        screen:onKey(key)
    end
end

local function onSave()
    return st:save()
end

local function onLoad(saved)
    st:load(saved)
end

return {
    engineHandlers = {
        onFrame = onFrame,
        onKeyPress = onKeyPress,
        onSave = onSave,
        onLoad = onLoad,
        onUpdate = function(dt) effects:onUpdate(dt) end,
    },
    eventHandlers = {
        UiModeChanged = function(data)
            effects:onUiModeChanged(data)
            if screen:isOpen() and data.newMode ~= 'Interface' then
                closeScreen()
            end
        end,
        SimplePerks_Vanish = function(data) effects:onVanish(data) end,
    },
    interfaceName = 'SimplePerks',
    interface = {
        version = 1,
        --- Confirmed rank of a perk (0 when not taken).
        getRank = function(id) return st:confirmedRank(id) end,
        open = openScreen,
    },
}
