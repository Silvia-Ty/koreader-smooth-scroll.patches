--[[
Unofficial user patch for KOReader: smooth touch scrolling.

ScrollableContainer:
 - the content follows the finger live while dragging, instead of jumping
   only when the finger is lifted;
 - after a flick the content keeps gliding and slows down (inertia), like on
   a phone; touching the screen stops it at once;
 - quick back-and-forth strokes ("multiswipe") no longer close windows that
   close on a multiswipe (e.g. Rakuyomi's manga details).

Install: copy this file to koreader/patches/ and restart KOReader.
(Not available in the F-Droid build of KOReader, which disables patches.)
License: AGPL-3.0 (same as KOReader).
--]]

local ScrollableContainer = require("ui/widget/container/scrollablecontainer")

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Screen = Device.screen

-- Reader (books): on a real LCD, use the full panning rate (30 updates per
-- second). KOReader's "low pan rate" option is meant for E-Ink screens; if it
-- is switched on, scrolling a book updates only twice per second and looks choppy.
if not Device:hasEinkScreen() then
    Screen.low_pan_rate = false
end

-- Inertia settings (idea and values taken from KOReader's ReaderScrolling)
local INTERVAL = 1 / 30                 -- seconds between two glide steps
local FRICTION = 0.2                    -- the lower, the sooner the glide stops
local END_STEP = Screen:scaleBySize(10) -- below this step size, stop sooner
local MIN_START_SPEED = Screen:scaleBySize(150) -- px/s needed to start a glide
local MAX_SPEED = Screen:scaleBySize(6000)      -- px/s, upper limit
local STOP_SPEED = Screen:scaleBySize(30)       -- px/s, glide ends below this
local MAX_PAUSE_S = 0.3                 -- no glide if the finger rested this long

local orig_init = ScrollableContainer.init
local orig_touch = ScrollableContainer.onScrollableTouch
local orig_swipe = ScrollableContainer.onScrollableSwipe
local orig_pan_release = ScrollableContainer.onScrollablePanRelease
local orig_close = ScrollableContainer.onCloseWidget
local orig_reset = ScrollableContainer.reset

local function clamp(v)
    if v > MAX_SPEED then return MAX_SPEED end
    if v < -MAX_SPEED then return -MAX_SPEED end
    return v
end

-- On/off switch for the glide, saved in KOReader's settings (default: on).
local SETTING_INERTIA = "smooth_scroll_inertia"

local function inertiaEnabled()
    return G_reader_settings:nilOrTrue(SETTING_INERTIA)
end

-- Menu entry under "Settings" (file browser and reader).
do
    local _ = require("gettext")
    local menu_item = {
        text = _("Inertial scrolling in lists and windows"),
        help_text = _("Smooth scroll patch: after a flick, the content keeps gliding and slows down."),
        checked_func = inertiaEnabled,
        callback = function()
            G_reader_settings:flipNilOrTrue(SETTING_INERTIA)
        end,
    }
    local function addMenuEntry(menu_module, order_module)
        local order = require(order_module)
        if order.setting then
            local pos = #order.setting + 1
            for i, id in ipairs(order.setting) do
                if id == "device" then
                    pos = i + 1
                    break
                end
            end
            table.insert(order.setting, pos, "smooth_scroll")
        end
        local Menu = require(menu_module)
        local orig_set_update = Menu.setUpdateItemTable
        Menu.setUpdateItemTable = function(self, ...)
            self.menu_items.smooth_scroll = menu_item
            return orig_set_update(self, ...)
        end
    end
    addMenuEntry("apps/filemanager/filemanagermenu", "ui/elements/filemanager_menu_order")
    addMenuEntry("apps/reader/modules/readermenu", "ui/elements/reader_menu_order")
end

function ScrollableContainer:_ssStopGlide()
    if self._ss_glide_fn then
        UIManager:unschedule(self._ss_glide_fn)
        self._ss_glide_fn = nil
    end
end

-- Keep scrolling after the finger was lifted, slowing down step by step.
function ScrollableContainer:_ssStartGlide()
    self:_ssStopGlide()
    if not inertiaEnabled() or not self._is_scrollable or not self._ss_last_t then
        return
    end
    if time.to_s(time.now() - self._ss_last_t) >= MAX_PAUSE_S then
        return -- the finger rested before it was lifted
    end
    local vx, vy = self._ss_vx or 0, self._ss_vy or 0
    if math.abs(vx) + math.abs(vy) < MIN_START_SPEED then
        return
    end

    local last = time.now()
    local just_reschedule = false
    local fn
    fn = function()
        if not self._is_scrollable then
            self._ss_glide_fn = nil
            return
        end
        if just_reschedule then
            -- Let KOReader handle input before the next step, so a touch can stop us.
            just_reschedule = false
            UIManager:scheduleIn(INTERVAL, fn)
            return
        end
        local now = time.now()
        local dt = time.to_s(now - last)
        last = now
        local decay = FRICTION ^ dt
        vx, vy = vx * decay, vy * decay
        local dx, dy = vx * dt, vy * dt
        if math.abs(dx) < END_STEP and math.abs(dy) < END_STEP then
            vx, vy = vx * (2 / 3), vy * (2 / 3)
        end
        local old_x, old_y = self._scroll_offset_x, self._scroll_offset_y
        self:_scrollBy(dx, dy)
        local moved = self._scroll_offset_x ~= old_x or self._scroll_offset_y ~= old_y
        if moved and math.abs(vx) + math.abs(vy) > STOP_SPEED then
            just_reschedule = true
            UIManager:nextTick(fn)
        else
            self._ss_glide_fn = nil
        end
    end
    self._ss_glide_fn = fn
    UIManager:scheduleIn(INTERVAL, fn)
end

function ScrollableContainer:onCloseWidget()
    self:_ssStopGlide()
    return orig_close(self)
end

function ScrollableContainer:reset()
    self:_ssStopGlide()
    return orig_reset(self)
end

-- Several quick strokes in a row are recognised by KOReader as one
-- "multiswipe", and many windows close on it (e.g. Rakuyomi's manga details).
-- With smooth scrolling you flick quickly and often, so swallow it when it
-- happens over a scrollable area.
function ScrollableContainer:init()
    orig_init(self)
    if self.ges_events then
        self.ges_events.ScrollableMultiSwipe = {
            GestureRange:new{
                ges = "multiswipe",
                range = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
            },
        }
    end
end

function ScrollableContainer:onScrollableMultiSwipe(_, ges)
    if not self._is_scrollable then
        return false
    end
    -- The finger may have touched down just outside the area and then moved in:
    -- accept it when it started inside, or when this container was dragged.
    if not self._ss_panned and ges.pos and not ges.pos:intersectWith(self.dimen) then
        return false
    end
    self._ss_panned = false
    self._scrolling = false
    self:_ssStartGlide()
    return true
end

-- A new finger contact: stop any glide and forget what the last drag did.
function ScrollableContainer:onScrollableTouch(arg, ges)
    self:_ssStopGlide()
    self._ss_last_x, self._ss_last_y = 0, 0
    self._ss_panned = false
    self._ss_last_t = nil
    self._ss_vx, self._ss_vy = 0, 0
    return orig_touch(self, arg, ges)
end

-- Dragging: "ges.relative" is the total distance since the finger went down,
-- so we scroll by the difference to the previous event, right away.
function ScrollableContainer:onScrollablePan(_, ges)
    if not self._is_scrollable then
        return false
    end
    if ges.pos:intersectWith(self.dimen) or self._scrolling or self._touch_pre_pan_was_inside then
        self._touch_pre_pan_was_inside = false
        self._scrolling = true
        if ges.relative then
            self._ss_panned = true
            local rx, ry = ges.relative.x, ges.relative.y
            local dx = rx - (self._ss_last_x or 0)
            local dy = ry - (self._ss_last_y or 0)
            self._ss_last_x, self._ss_last_y = rx, ry

            -- Remember how fast the finger moves (smoothed), for the glide.
            local now = time.now()
            if self._ss_last_t then
                local dt = time.to_s(now - self._ss_last_t)
                if dt < 0.008 then dt = 0.008 end
                local ivx, ivy = -dx / dt, -dy / dt
                self._ss_vx = clamp(0.6 * ivx + 0.4 * (self._ss_vx or ivx))
                self._ss_vy = clamp(0.6 * ivy + 0.4 * (self._ss_vy or ivy))
            end
            self._ss_last_t = now

            if dx ~= 0 or dy ~= 0 then
                self:_scrollBy(-dx, -dy)
            end
        end
        return true
    end
    return false
end

-- Finger lifted after a drag: everything was already scrolled live.
function ScrollableContainer:onScrollablePanRelease(arg, ges)
    if self._is_scrollable and self._ss_panned then
        self._ss_panned = false
        self._scrolling = false
        self._scroll_relative_x = nil
        self._scroll_relative_y = nil
        self:_ssStartGlide()
        return true
    end
    return orig_pan_release(self, arg, ges)
end

-- A fast drag ends as a "swipe" instead of a "pan_release". The content has
-- already moved with the finger, so do not scroll a second time.
function ScrollableContainer:onScrollableSwipe(arg, ges)
    if self._is_scrollable and self._ss_panned then
        self._ss_panned = false
        self._scrolling = false
        self:_ssStartGlide()
        return true
    end
    return orig_swipe(self, arg, ges)
end
