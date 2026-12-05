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

-- Engine-side residue (documented: the native platform chain sometimes leaves mixed sizes, and
-- the native bounce animation's end size is the gamepad constant): inject it after a switch and
-- expect the heartbeat guard to heal native slots 3-7 within one tick, without touching clones.
H.test("injected mixed-size residue on native slots is healed by the next heartbeat", function()
  H.reset({ sv = function(sv) sv.barPreset = "dynamic"; sv.barSingleUlt = true end })
  local L = H.layout()
  L.getLayout("keyboard").ultScale = 135
  H.menuSet(H.menu("Ultimate Scale (Keyboard)"), 135)
  H.ctrl("ActionButton3FlipCard"):SetDimensions(61, 61)
  H.ctrl("ActionButton5FlipCard"):SetDimensions(61, 61)
  H.ctrl("ActionButton43FlipCard"):SetDimensions(61, 61) -- clone: must be left alone by the guard
  H.tick(1)
  H.expect.eq(select(1, H.localDims("ActionButton3FlipCard")), 47, "slot 3 FlipCard healed")
  H.expect.eq(select(1, H.localDims("ActionButton5FlipCard")), 47, "slot 5 FlipCard healed")
  H.expect.eq(select(1, H.localDims("ActionButton8FlipCard")), 47, "ult FlipCard stays 47 local")
  H.expect.near(H.scale("ActionButton8"), 1.35, 0.001, "ult scale untouched by the heal")
  H.expect.eq(select(1, H.localDims("ActionButton43FlipCard")), 61, "clone not touched by the native guard")
end)
