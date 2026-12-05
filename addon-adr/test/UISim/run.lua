-- Headless simulator entry: lua test/UISim/run.lua [scenario-name ...]
-- Loads real ESO constants/events from the LuaLS definitions, builds the mock world, loads the
-- real addon sources, runs every scenario in scenarios/ (or the named ones). Exit code = failures.
local here = arg[0]:match("^(.*)[/\\]") or "."
package.path = here .. "/?.lua;" .. here .. "/?/init.lua;" .. package.path

local defs = os.getenv("ADR_SIM_DEFS") or "C:/Users/Cloudor/git/eso-addons/luals-defs/esoapi/"
-- the generated defs list every constant the dump has no value for as `NAME = nil`; they are
-- opaque enums (event codes, hotbar categories, mechanic flags...), so give each a unique
-- pseudo code - the real numbers never matter to the addon logic
local function fillNilConstants(path)
  local f = assert(io.open(path, "rb")); local text = f:read("*a"); f:close()
  local n = 0
  for name in text:gmatch("([A-Z][A-Z0-9_]*) = nil\r?\n") do
    n = n + 1
    rawset(_G, name, 300000 + n)
  end
  return n
end
local filled = fillNilConstants(defs .. "_constants.lua") + fillNilConstants(defs .. "_events.lua")
dofile(defs .. "_constants.lua")
dofile(defs .. "_events.lua")
-- the generated defs leave a few anchor constants nil; real values (bitmask TOP=1 LEFT=2 BOTTOM=4 RIGHT=8)
TOP, TOPLEFT, TOPRIGHT = 1, 3, 9
dofile(here .. "/mock/esoui_constants.lua")

local C = require("mock.control")
local E = require("mock.engine")
require("mock.actionbar")
local H = require("harness")
H.repoDir = here .. "/../../"
_G.H = H

print(string.format('sim: %d value-less constants filled with pseudo codes', filled))
local only = {}
for i = 1, #arg do only[arg[i]] = true end
local list = {}
local lfs = io.popen('ls "' .. here .. '/scenarios"')
for name in lfs:lines() do list[#list + 1] = name end
lfs:close()
table.sort(list)
for _, name in ipairs(list) do
  local base = name:gsub("%.lua$", "")
  if #arg == 0 or only[base] or only[name] then
    dofile(here .. "/scenarios/" .. name)
  end
end

os.exit(H.run())
