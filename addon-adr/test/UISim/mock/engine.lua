-- Engine/environment mock: events, updates, animations, timers, typed data stubs,
-- SavedVariables, LibAddonMenu-2.0, strict globals (an undefined global is an error, so a
-- missing stub surfaces instead of being silently auto-mocked).
local M = {}
M.clock = 0
M.state = {
  gamepad = false,
  showGamepadKeybinds = true,
  activeHotbar = HOTBAR_CATEGORY_PRIMARY,
  weaponPair = ACTIVE_WEAPON_PAIR_MAIN,
  companion = false,
  uiScale = 1,
  verbose = false,
}
M.timers = {}
M.playingTimelines = {}
M.platformStyles = {}

-- events ---------------------------------------------------------------------
local EM = {}
M.EM = EM
EM.events = {}
EM.updates = {}
EM.filters = {}
function EM:RegisterForEvent(name, event, fn)
  local list = EM.events[event]
  if not list then list = {}; EM.events[event] = list end
  table.insert(list, { name = name, fn = fn })
end
function EM:UnregisterForEvent(name, event)
  local list = EM.events[event] or {}
  for i = #list, 1, -1 do
    if list[i].name == name then table.remove(list, i) end
  end
end
function EM:RegisterForUpdate(name, ms, fn)
  table.insert(M.updates, { name = name, ms = ms, fn = fn, elapsed = 0 })
end
function EM:UnregisterForUpdate(name)
  for i = #M.updates, 1, -1 do
    if M.updates[i].name == name then table.remove(M.updates, i) end
  end
end
function EM:AddFilterForEvent(name, event, ...) end
EVENT_MANAGER = EM

function M.fire(event, ...)
  local list = EM.events[event]
  if not list then return 0 end
  local n = 0
  local copy = {}
  for i, e in ipairs(list) do copy[i] = e end
  for _, e in ipairs(copy) do
    if e.fn then e.fn(event, ...) end
    n = n + 1
  end
  return n
end

-- timers/animations advance with the clock (one harness tick = 100ms) -------------
function zo_callLater(fn, ms)
  table.insert(M.timers, { due = M.clock + (ms or 0), fn = fn })
end

local Anim = {}
Anim.__index = Anim
local Timeline = {}
Timeline.__index = Timeline
function Anim:SetDuration(d) self.duration = d end
function Anim:SetDelay(d) self.delay = d end
function Anim:SetStartAndEndWidth(a, b) self.startW, self.endW = a, b end
function Anim:SetStartAndEndHeight(a, b) self.startH, self.endH = a, b end
function Anim:SetScaleValues(a, b) self.startScale, self.endScale = a, b end
function Anim:SetAlphaValues(a, b) self.startAlpha, self.endAlpha = a, b end
function Anim:SetTranslateDeltas() end
function Anim:SetTranslateOffsets() end
function Anim:SetEasingFunction() end
function Anim:SetHandler(name, fn) self.handlers[name] = fn end
local function newTimeline(virtualName)
  return setmetatable({ anims = {}, handlers = {}, virtualName = virtualName, playing = false, progress = 0,
    firedHalf = false }, Timeline)
end
function Timeline:InsertAnimation(animType, control)
  local a = setmetatable({ handlers = {}, animType = animType, control = control, duration = 200, delay = 0 }, Anim)
  table.insert(self.anims, a)
  return a
end
function Timeline:GetFirstAnimation() return self.anims[1] end
function Timeline:GetLastAnimation() return self.anims[#self.anims] end
function Timeline:GetAnimation(i) return self.anims[i + 1] end
function Timeline:GetNumAnimations() return #self.anims end
function Timeline:SetHandler(name, fn) self.handlers[name] = fn end
function Timeline:ClearAnimationCallbacks() self.handlers = {} end
function Timeline:PlayFromStart()
  self.playing, self.progress, self.firedHalf = true, 0, false
  M.playingTimelines[self] = true
end
function Timeline:Stop()
  if not self.playing then return end
  self.playing = false
  M.playingTimelines[self] = nil
  if self.handlers.OnStop then self.handlers.OnStop(self) end
end
function Timeline:IsPlaying() return self.playing end
function Timeline:GetProgress() return self.progress end
function Timeline:GetDuration()
  local d = 0
  for _, a in ipairs(self.anims) do d = d + a.duration + a.delay end
  return d
end
local function fireAnimStop(a, tl)
  if a.handlers.OnStop then a.handlers.OnStop(tl) end
end
local function applyEnd(a)
  local c = a.control
  if not c then return end
  if a.animType == ANIMATION_SCALE and a.endScale then c:SetScale(a.endScale) end
  if a.animType == ANIMATION_ALPHA and a.endAlpha then c:SetAlpha(a.endAlpha) end
  -- SIZE/TRANSLATE: positions are re-asserted by the addon's callbacks; not modelled
end
local AM = {}
ANIMATION_MANAGER = AM
function AM:CreateTimelineFromVirtual(name, control)
  local tl = newTimeline(name)
  if name == "HotbarSwapAnimation" or name == "BackBarSwapAnimation" then
    local first = tl:InsertAnimation(ANIMATION_SIZE, control)
    first:SetDuration(200)
    local last = tl:InsertAnimation(ANIMATION_SIZE, control)
    last:SetDuration(200)
    last:SetDelay(200)
  elseif name == "ActionSlotBounceAnimation" then
    tl:InsertAnimation(ANIMATION_SIZE, control)
  else
    tl:InsertAnimation(ANIMATION_TEXTURE, control)
  end
  return tl
end
function AM:CreateTimeline() return newTimeline() end
function M.advanceTimelines(dt)
  for tl in pairs(M.playingTimelines) do
    local total = tl:GetDuration()
    if total <= 0 then total = 1 end
    tl.progress = math.min(1, tl.progress + dt / total)
    if not tl.firedHalf and tl.progress >= 0.5 and tl.anims[1] then
      tl.firedHalf = true
      fireAnimStop(tl.anims[1], tl)
    end
    if tl.progress >= 1 then
      for _, a in ipairs(tl.anims) do applyEnd(a) end
      local last = tl.anims[#tl.anims]
      if last then fireAnimStop(last, tl) end
      if tl.handlers.OnStop then tl.handlers.OnStop(tl) end
      tl.playing = false
      M.playingTimelines[tl] = nil
    end
  end
end

function M.tick(dt)
  dt = dt or 100
  M.clock = M.clock + dt
  M.advanceTimelines(dt)
  for i = #M.timers, 1, -1 do
    local t = M.timers[i]
    if t.due <= M.clock then
      table.remove(M.timers, i)
      t.fn()
    end
  end
  for _, u in ipairs(M.updates) do
    u.elapsed = u.elapsed + dt
    if u.elapsed >= u.ms then
      u.elapsed = 0
      u.fn()
    end
  end
  if M.onTick then M.onTick() end
end

-- misc engine ---------------------------------------------------------------
function d(...)
  if M.state.verbose then print(...) end
end
SLASH_COMMANDS = {}
CALLBACK_MANAGER = { callbacks = {} }
function CALLBACK_MANAGER:RegisterCallback(name, fn)
  self.callbacks[name] = self.callbacks[name] or {}
  table.insert(self.callbacks[name], fn)
end
function CALLBACK_MANAGER:FireCallbacks(name, ...)
  for _, fn in ipairs(self.callbacks[name] or {}) do fn(name, ...) end
end
function M.fireCallback(name, ...) CALLBACK_MANAGER:FireCallbacks(name, ...) end

function GetGameTimeMilliseconds() return M.clock end
function IsInGamepadPreferredMode() return M.state.gamepad end
function GetActiveHotbarCategory() return M.state.activeHotbar end
function GetActiveWeaponPairInfo() return M.state.weaponPair, false end
function DoesUnitExist(unit) return unit == "player" or (unit == "companion" and M.state.companion) end
function HasActiveCompanion() return M.state.companion end
function IsUnitDead() return false end
function IsUnitInCombat() return false end
function GetUnitLevel() return 50 end
function GetWeaponSwapUnlockedLevel() return 20 end
function GetUnitPower() return 0 end
function GetUnitPowerInfo() return 0, 1000 end
function GetSlotAbilityCost() return 100 end
function GetItemLink() return "|H0:item:1|h|H" end
function GetItemLinkIcon() return "/esoui/art/icons/ability.dds" end
function GetSetting_Bool() return false end
function GetSetting() return 0 end
function ZO_Keybindings_ShouldShowGamepadKeybind() return M.state.showGamepadKeybinds end
function zo_strformat(fmt, ...) return string.format(fmt, ...) end
function GetString(id) return "S" .. tostring(id) end
function zo_callLater(fn, ms) table.insert(M.timers, { due = M.clock + (ms or 0), fn = fn }) end
function zo_mixin(dst, ...)
  for i = 1, select("#", ...) do
    for k, v in pairs(select(i, ...)) do dst[k] = v end
  end
  return dst
end
function zo_round(v) return math.floor(v + 0.5) end
function zo_floor(v) return math.floor(v) end
function zo_ceil(v) return math.ceil(v) end
function zo_abs(v) return math.abs(v) end
function zo_clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
function zo_max(a, b) return math.max(a, b) end
function zo_min(a, b) return math.min(a, b) end
function zo_strformat(fmt, ...) return string.format(fmt, ...) end
function PlaySound() end
function GetInterfaceColor() return 0.5, 0.5, 0.5, 1 end
function CallSecureProtected(fn, ...) return fn(...) end
function GetUIMousePosition() return M.mouseX or 0, M.mouseY or 0 end
function GetControl(name) return M.controlRegistry[name] end
function GetEventManager() return EM end
function GetCurrentQuickslot() return 1 end
function GetSlotType() return ACTION_TYPE_ABILITY end
function GetSlotTexture(slot) return "/esoui/art/icons/ability_" .. tostring(slot) .. ".dds" end
function GetSlotBoundId() return 1 end
function GetAbilityName() return "Ability" end
function GetAbilityIcon() return "/esoui/art/icons/ability.dds" end
function IsSlotUsed() return true end
function GetActionSlotEffectTimeRemaining() return 0 end
function GetActionSlotEffectDuration() return 0 end
function GetActionSlotEffectStackCount() return 0 end
function GetAbilityDuration() return 0 end
function GetUnitMaxPower() return 1000 end
function IsUnitAlive() return true end
function GetUnitName() return "Player" end
function GetUnitDisplayName() return "@player" end
function GetDisplayName() return "@player" end
function GetCurrentCharacterId() return 1 end
function IsPlayerMoving() return false end
function GetRaidBonusIconString() return "" end

function ZO_PostHook(object, method, hook)
  local original = object[method]
  object[method] = function(...)
    local a, b, c, d, e, f, g, h, i, j = original(...)
    hook(...)
    return a, b, c, d, e, f, g, h, i, j
  end
end
function ZO_PreHook(object, method, hook)
  local original = object[method]
  object[method] = function(...)
    local a, b, c = hook(...)
    if a ~= nil then return a, b, c end
    return original(...)
  end
end

-- platform style: callback fires immediately and again on the platform event (after the native chain)
local PlatformStyle = {}
PlatformStyle.__index = PlatformStyle
function PlatformStyle:New(callback, keyboardStyle, gamepadStyle)
  local s = setmetatable({ callback = callback, keyboard = keyboardStyle, gamepad = gamepadStyle }, PlatformStyle)
  table.insert(M.platformStyles, s)
  callback(keyboardStyle, gamepadStyle)
  return s
end
ZO_PlatformStyle = PlatformStyle
function M.runPlatformStyles()
  for _, s in ipairs(M.platformStyles) do s.callback(s.keyboard, s.gamepad) end
end

-- SavedVariables (deep-merge defaults; persists across reloadUI within one simulator run)
local SV = {}
ZO_SavedVars = SV
M.svStore = {}
local function mergeInto(t, defaults)
  for k, v in pairs(defaults) do
    if type(v) == "table" then
      if type(t[k]) ~= "table" then t[k] = {} end
      mergeInto(t[k], v)
    elseif t[k] == nil then
      t[k] = v
    end
  end
  return t
end
local function newSV(name, defaults)
  local store = M.svStore[name]
  if not store then store = {}; M.svStore[name] = store end
  local sv = setmetatable({}, { __index = store, __newindex = function(_, k, v) store[k] = v end })
  mergeInto(store, defaults or {})
  return sv
end
function SV:New(name, version, namespace, defaults) return newSV(name .. "::char", defaults) end
function SV:NewAccountWide(name, version, namespace, defaults) return newSV(name .. "::acct", defaults) end

-- LibAddonMenu-2.0: options are captured so scenarios can flip settings through setFunc
local LAM = { panels = {}, options = {} }
LibAddonMenu2 = LAM
LAM.util = {}
function LAM.util.GetStringFromValue(v) if type(v) == "function" then return v() end return v end
function LAM.util.RequestRefreshIfNeeded() end
function LAM:RegisterAddonPanel(id, data) self.panels[id] = data end
local function flatten(options, out, path)
  for _, o in ipairs(options) do
    table.insert(out, { option = o, path = path })
    if o.controls then flatten(o.controls, out, (path or "") .. "/" .. tostring(o.name)) end
  end
end
function LAM:RegisterOptionControls(panel, options)
  flatten(options, self.options)
end

-- strict globals: anything not defined here or in the constants is an error - EXCEPT optional
-- third-party addon globals the addon probes for presence (nil when that addon is absent)
M.optionalGlobals = { FancyActionBar = true, Azurah = true, BUI = true, BanditsUserInterface = true, dui = true,
  ScootworksCombat = true, LibStub = true, LibAddonMenu = true, ZO_ObjectPool = true, g_activeWeaponSwapInProgress = true,
  ACTION_BAR_FRAGMENT = true, g_actionBarButtons = true, ADR_EMBED_SV_NAME = true, ADR_EMBED = true, ADR_EMBED_SKIP = true,
  AZURAH = true, Wykkyd = true,harvens = true }
setmetatable(_G, {
  __index = function(_, k)
    if M.optionalGlobals[k] then return nil end
    -- event / setting enums the generated defs list without a value: stable pseudo codes
    -- (opaque registry keys; the real numbers do not matter for the simulator)
    if type(k) == "string" and (k:match("^EVENT_[A-Z_]+$") or k:match("^[A-Z_]*SETTING[A-Z_]*$")) then
      local id = 200000 + #k * 131 + (k:byte(-1) or 0)
      rawset(_G, k, id)
      return id
    end
    -- string ids (SI_*): stable pseudo ids; GetString() renders them back
    if type(k) == "string" and k:match("^SI_") then
      local id = 100000 + #k * 131 + (k:byte(-1) or 0)
      rawset(_G, k, id)
      return id
    end
    error("SIM: undefined global '" .. tostring(k) .. "'", 2)
  end,
  __newindex = function(t, k, v)
    rawset(t, k, v)
  end,
})

function ZO_Dialogs_ShowDialog() end
function IsSlotToggled() return false end
function GetAbilityTargetType() return 0 end
function GetAbilityCastTime() return 0 end
function GetAbilityChannelTime() return 0 end
function GetSlotAbilityId() return 1 end
function GetActionSlotEffectInfo() return nil end
function GetCurrentZoom() return 1 end
function GetNumBuffs() return 0 end
function GetAbilityDescription() return "" end
function GetAbilityFlavorText() return "" end
function GetAbilityIconPath() return "/icon.dds" end
function GetAbilityProgressionXPInfoFromAbilityId() return false, nil end
function GetAbilityProgressionInfo() return nil end
function GetAbilityProgressionAbilityInfo() return nil end
function GetNumAbilities() return 0 end
function GetCraftedAbilityScriptDescription() return "" end
function GetAbilityIdForCraftedAbilityId() return nil end
function GetCraftedAbilityActiveScriptIds() return {} end
function GetAbilityFrequencyMS() return 0 end
function IsAbilityPassive() return false end
function GetAbilityDuration() return 0 end
function GetUnitClassId() return 1 end
function IsUnitInStealth() return false end
function GetUnitStealthState() return 0 end
function DoesUnitHaveAttribute() return true end
function GetUnitAttribute() return 100 end
function IsUnitUsingWeapon() return false end
function GetUnitWeaponPair() return 1 end
function IsUnitSwimming() return false end
function GetGameTimeSeconds() return M.clock / 1000 end
function GetFrameTimeSeconds() return 0.016 end
function GetFrameDeltaTimeMilliseconds() return 16 end
function IsUnitGrouped() return false end
function GetGroupGroupUnitTagByIndex() return nil end
function GetGroupSize() return 0 end
function GetUnitBuffInfo() return nil end

return M
