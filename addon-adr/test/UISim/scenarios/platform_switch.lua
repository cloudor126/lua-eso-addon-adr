-- Platform switch gamepad -> keyboard in the dynamic preset with the single-ult option and an
-- ultimate scale: native slots 3-7 must end up keyboard-sized (slot 50, FlipCard 47 local), the
-- ultimate keeps its own scale. Mirrors the in-game report "native icons overflow their frames".
local function nativeDims(slot)
  local fc = "ActionButton" .. slot .. "FlipCard"
  local sw, sh = H.dims("ActionButton" .. slot)
  local fw, fh = H.dims(fc)
  return sw, fw
end

H.test("gamepad -> keyboard, dynamic + single ult + scale: slots 3-7 keyboard-sized", function()
  H.reset({ gamepad = true, sv = function(sv) sv.barPreset = "dynamic"; sv.barSingleUlt = true end })
  local L = H.layout()
  local kb = L.getLayout("keyboard")
  kb.ultScale = 135
  local gp = L.getLayout("gamepad")
  gp.ultScale = 100
  H.expect.eq(H.scale("ActionButton8"), 1, "gamepad ult scale (gamepad value)")
  H.gamepad(false)
  local w3 = select(1, nativeDims(3))
  local fw3 = select(2, nativeDims(3))
  H.expect.eq(w3, 50, "slot 3 width after switch")
  H.expect.eq(fw3, 47, "slot 3 FlipCard width after switch")
  H.expect.near(H.scale("ActionButton8"), 1.35, 0.001, "keyboard ult scale applied")
  H.swap()
  fw3 = select(2, nativeDims(3))
  H.expect.eq(fw3, 47, "slot 3 FlipCard width after a weapon swap")
  H.tick(10)
  fw3 = select(2, nativeDims(3))
  H.expect.eq(fw3, 47, "slot 3 FlipCard width after 1s of heartbeats")
end)
