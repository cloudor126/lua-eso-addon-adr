-- Phase-1 leftovers that are logic, not visuals: close them here instead of in game.
--  * flip animation start/end sizes follow the local FlipCard size at bar scale 150%
--  * bar offsets are clamped to the screen
--  * cooldown edge and keyboard ult charge bar use local sizes at bar scale 150%
local function animSizes(button)
  local tl = button.hotbarSwapAnimation
  local first, last = tl:GetFirstAnimation(), tl:GetLastAnimation()
  return first.startW, first.startH, first.endW, first.endH, last.endW, last.endH
end

H.test("flip animation sizes at 150% are the local FlipCard size (47), not the screen size", function()
  H.reset({ sv = function(sv) sv.barPreset = "dynamic" end })
  H.setSv("barLayout", nil)
  H.layout().getLayout("keyboard").scale = 150
  H.layout().apply()
  H.tick(2)
  local nb = H.backbar() -- unused; keep lint quiet
  local b3 = ZO_ActionBar_GetButton(3)
  H.expect.near(H.scale("ActionButton3FlipCard"), 1.5, 0.001, "slot 3 effective scale")
  b3:ApplyStyle(ZO_GetPlatformTemplate("ZO_ActionButton")) -- native HandleSlotChanged path
  local sw, sh, ew, eh, lw, lh = animSizes(b3)
  H.expect.eq(sw, 47, "first anim start width")
  H.expect.eq(sh, 47, "first anim start height")
  H.expect.eq(ew, 47, "first anim end width")
  H.expect.eq(eh, 0, "first anim end height (collapse)")
  H.expect.eq(lw, 47, "last anim end width")
  H.expect.eq(lh, 47, "last anim end height")
end)

H.test("bar offsets +-600 are clamped to the screen (keyboard, 100%)", function()
  H.reset({ sv = function(sv) sv.barPreset = "dynamic" end })
  local L = H.layout()
  local kb = L.getLayout("keyboard")
  kb.offsetX, kb.offsetY = 600, 600
  L.apply()
  H.tick(2)
  local l, t, r, b = H.rect("ZO_ActionBar1")
  H.expect.truthy(r <= 1920 and l >= 0 - 0.01 and b <= 1080 + 0.01 and t >= 0, "bar inside screen after +600/+600")
  kb.offsetX, kb.offsetY = -600, -600
  L.apply()
  H.tick(2)
  l, t, r, b = H.rect("ZO_ActionBar1")
  H.expect.truthy(l >= -0.01 and t >= 0 - 0.01, "bar inside screen after -600/-600")
  kb.offsetX, kb.offsetY = 0, 0
  L.apply()
end)

H.test("cooldown edge and ult charge bar use local sizes at 150%", function()
  H.reset({ sv = function(sv) sv.barPreset = "dynamic" end })
  H.layout().getLayout("keyboard").scale = 150
  H.layout().apply()
  H.tick(2)
  local b3 = ZO_ActionBar_GetButton(3)
  b3:SetCooldownPercentComplete(0.5)
  local iconW = select(1, H.localDims("ActionButton3Icon"))
  local edgeW = select(1, H.localDims("ActionButton3CooldownEdge"))
  H.expect.eq(edgeW, iconW, "cooldown edge width == icon local width")
  local a = H.anchor("ActionButton3CooldownEdge")
  H.expect.near(a.oy, 0.5 * iconW, 0.01, "cooldown edge offset = (1-pct) * icon local height")
  local b8 = ZO_ActionBar_GetButton(8)
  b8.currentUltimateMax = 1000
  local bar = H.ctrl("ActionButton8UltimateBar")
  bar:SetHidden(false)
  H.ctrl("ActionButton8LeadingEdge"):SetHidden(false)
  b8:SetUltimateMeter(500)
  local barH = select(2, H.localDims("ActionButton8UltimateBar"))
  H.expect.eq(barH, 25, "charge bar height = floor(50 * (1 - 0.5)) local")
  H.expect.near(H.anchor("ActionButton8LeadingEdge").oy, 20, 0.01, "leading edge at yOffset - 5")
end)
