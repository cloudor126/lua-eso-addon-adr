-- Harness: loads the REAL addon sources (manifest order, tokens substituted) against the mock
-- environment and exposes a scenario API. Nothing here ships with the addon.
local C = require("mock.control")
local E = require("mock.engine")
local AB = require("mock.actionbar")

local H = {}
H.tests = {}
H.srcDir = os.getenv("ADR_SIM_SRC") -- override to run the same scenarios against another revision
H.repoDir = os.getenv("ADR_SIM_REPO") or ("../../")

local function readFile(path)
  local f = assert(io.open(path, "rb"), "cannot open " .. path)
  local s = f:read("*a")
  f:close()
  return s
end

local MANIFEST = {
  "src/Addon.lua", "src/Utils.lua", "i18n/en.lua", "src/Settings.lua",
  "src/UpgradeNotice.lua", "src/Models.lua", "src/Core.lua", "src/Layout.lua", "src/Views.lua",
  "src/MiniBar.lua", "src/BackBar.lua", "src/Bar.lua", "src/Alert.lua", "src/ChatAlert.lua",
  "src/Patch.lua", "src/Debug.lua", "src/DebugWindow.lua",
}

function H.loadAddon()
  local base = H.srcDir or (H.repoDir .. "ActionDurationReminder/")
  for _, rel in ipairs(MANIFEST) do
    local src = readFile(base .. rel)
    src = src:gsub("@@ADDON_VERSION@@", "3.177"):gsub("@@ADDON_VERSION_NO@@", "031770"):gsub("@@API_VERSION@@", "101052")
    local chunk = assert(loadstring(src, "@" .. rel))
    chunk()
  end
end

-- world ----------------------------------------------------------------------
function H.reset(opts)
  opts = opts or {}
  C.registry = {}
  C.bump()
  E.EM.events, E.updates, E.timers, E.playingTimelines, E.platformStyles = {}, {}, {}, {}, {}
  E.clock = 0
  E.state.gamepad = opts.gamepad or false
  E.state.companion = opts.companion or false
  E.state.activeHotbar = HOTBAR_CATEGORY_PRIMARY
  E.state.weaponPair = ACTIVE_WEAPON_PAIR_MAIN
  if not opts.persistSV then E.svStore = {} end
  LibAddonMenu2.options, LibAddonMenu2.panels = {}, {} -- options belong to the previous module instances
  E.onTick = C.bump
  C.rootW, C.rootH, C.rootScale = 1920, 1080, 1
  C.GuiRoot = C.new("GuiRoot", nil, "ROOT")
  C.GuiRoot:SetDimensions(1920, 1080)
  GuiRoot = C.GuiRoot
  E.controlRegistry = C.registry
  AB.build()
  H.loadAddon()
  E.fire(EVENT_ADD_ON_LOADED, "ActionDurationReminder")
  E.fire(EVENT_PLAYER_ACTIVATED)
  if opts.sv then opts.sv(H.sv()) end
  H.tick(opts.ticks or 4)
end

function H.tick(n)
  for _ = 1, (n or 1) do E.tick(100) end
end
function H.swap()
  AB.weaponSwap()
  H.tick(8)
end
function H.gamepad(flag)
  E.state.gamepad = flag and true or false
  AB.nativeApplyStyle()
  E.runPlatformStyles()
  E.fire(EVENT_GAMEPAD_PREFERRED_MODE_CHANGED, E.state.gamepad)
  H.tick(6)
end
function H.companion(flag)
  E.state.companion = flag and true or false
  E.fire(EVENT_ACTIVE_COMPANION_STATE_CHANGED)
  H.tick(3)
end

function H.sv() return ActionDurationReminder.load("Settings#M").getSavedVars() end
function H.setSv(key, value) H.sv()[key] = value end
function H.menu(namePart, pathPart)
  for _, e in ipairs(LibAddonMenu2.options) do
    local n = e.option.name
    if type(n) == "string" and n:find(namePart, 1, true) and (not pathPart or (e.path or ""):find(pathPart, 1, true)) then
      return e.option, e.path
    end
  end
  return nil
end
function H.menuSet(option, value)
  assert(option, "menu option not found")
  option.setFunc(value)
  H.tick(3)
end
function H.menuOrder()
  local out = {}
  for _, e in ipairs(LibAddonMenu2.options) do out[#out + 1] = (e.option.type or "?") .. ":" .. tostring(e.option.name) end
  return out
end

-- queries ----------------------------------------------------------------------
function H.ctrl(name) return C.registry[name] end
function H.hidden(name)
  local c = assert(H.ctrl(name), "no control " .. name)
  return c:IsControlHidden()
end
function H.ownHidden(name) return assert(H.ctrl(name), name):IsHidden() end
function H.scale(name) return assert(H.ctrl(name), name):GetScale() end
function H.ownScale(name) return assert(H.ctrl(name), name).scale end
function H.dims(name) local w, h = assert(H.ctrl(name), name):GetDimensions(); return w, h end
function H.localDims(name)
  local c = assert(H.ctrl(name), name)
  local w, h = c:GetDimensions()
  return w / c:GetScale(), h / c:GetScale()
end
function H.rect(name)
  local c = assert(H.ctrl(name), name)
  local r = c:resolveRect()
  return r.l, r.t, r.r, r.b
end
function H.anchor(name)
  local c = assert(H.ctrl(name), name)
  local valid, point, relTo, relPoint, ox, oy = c:GetAnchor(0)
  if not valid then return nil end
  return { point = point, relTo = relTo and relTo:GetName() or "?", relPoint = relPoint, ox = ox, oy = oy, n = c:GetNumAnchors() }
end
-- "visible" = not hidden (own + ancestors) AND on screen (the static preset parks the dynamic
-- clone row at -2000,-2000; Bar's heartbeat keeps re-showing it, harmlessly)
function H.onScreen(name)
  local c = H.ctrl(name)
  if not c or c:IsControlHidden() then return false end
  local l, t, r, b = c:resolveRect().l, c:resolveRect().t, c:resolveRect().r, c:resolveRect().b
  return r > -500 and l < C.rootW + 500 and b > -500 and t < C.rootH + 500
end
function H.visibleUlts()
  local names = { "ActionButton8", "ActionButton48", "ActionButton68", "ActionButton88" }
  local visible = {}
  for _, n in ipairs(names) do
    if H.onScreen(n) then visible[#visible + 1] = n end
  end
  return #visible, visible
end
function H.visibleLabel(name)
  local c = H.ctrl(name)
  return c ~= nil and not c:IsControlHidden()
end
function H.backbar() return ActionDurationReminder.load("BackBar#M") end
function H.layout() return ActionDurationReminder.load("Layout#M") end

-- assertions -----------------------------------------------------------------------
H.expect = {}
local function fail(msg) error(msg, 2) end
function H.expect.eq(a, b, what) if a ~= b then fail((what or "") .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end end
function H.expect.ne(a, b, what) if a == b then fail((what or "") .. ": expected ~= " .. tostring(b)) end end
function H.expect.near(a, b, eps, what)
  if math.abs(a - b) > (eps or 0.01) then fail((what or "") .. ": expected " .. tostring(b) .. " +- " .. tostring(eps or 0.01) .. ", got " .. tostring(a)) end
end
function H.expect.truthy(v, what) if not v then fail((what or "") .. ": expected truthy, got " .. tostring(v)) end end
function H.expect.falsy(v, what) if v then fail((what or "") .. ": expected falsy, got " .. tostring(v)) end end

function H.test(name, fn) H.tests[#H.tests + 1] = { name = name, fn = fn } end

function H.run()
  local failed = 0
  for _, t in ipairs(H.tests) do
    local ok, err = xpcall(t.fn, function(e) return debug.traceback(tostring(e), 2) end)
    if ok then
      print("PASS  " .. t.name)
    else
      failed = failed + 1
      print("FAIL  " .. t.name .. "\n      " .. tostring(err):gsub("\n", "\n      "))
    end
  end
  print(string.format("%d tests, %d failed", #H.tests, failed))
  return failed
end

return H
