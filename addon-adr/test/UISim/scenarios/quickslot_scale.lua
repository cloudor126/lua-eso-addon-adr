-- Phase 3: quickslot scale (100-200%, per platform). RIGHT-centre anchor stays fixed: the gap to
-- the weapon swap button and the vertical centring on it do not change; it grows up/down/left.
local function qsGeometry()
  local ql, qt, qr, qb = H.rect("QuickslotButton")
  local sl, st, sr, sb = H.rect("ZO_ActionBar1WeaponSwap")
  return qr, (qt + qb) / 2, qr - ql, sl, (st + sb) / 2
end

local function case(preset)
  H.reset({ sv = function(sv) sv.barPreset = preset end })
  local qr0, qc0, qw0, sl0, sc0 = qsGeometry()
  H.expect.near(sl0 - qr0, 5, 0.01, preset .. ": native gap to the weapon swap")
  -- vertical reference: the quickslot is centred on the weapon swap's NATIVE centre (in the static
  -- preset the swap itself glides between the two rows; the quickslot stays pinned, by design)
  local bl, bt = H.rect("ZO_ActionBar1")
  local nativeCentre = bt + (-4) + 29
  H.expect.near(qc0, nativeCentre, 0.01, preset .. ": centred on the weapon swap's native position")
  H.menuSet(H.menu("Quickslot Scale (Keyboard)"), 150)
  H.expect.near(H.scale("QuickslotButton"), 1.5, 0.001, preset .. ": quickslot scale")
  local qr, qc, qw, sl, sc = qsGeometry()
  H.expect.near(sl - qr, 5, 0.01, preset .. ": gap unchanged at 150%")
  H.expect.near(qc, nativeCentre, 0.01, preset .. ": still centred at 150%")
  H.expect.near(qw, qw0 * 1.5, 0.01, preset .. ": width x1.5")
  -- combined with the quickslot offset: offset applies on top, anchor semantics unchanged
  H.menuSet(H.menu("Quickslot Offset X"), 10)
  qr, qc, qw, sl, sc = qsGeometry()
  H.expect.near(sl - qr, 5 - 10, 0.01, preset .. ": offset shifts the gap")
  H.expect.near(H.scale("QuickslotButton"), 1.5, 0.001, preset .. ": scale kept with offset")
  H.menuSet(H.menu("Quickslot Scale (Keyboard)"), 100)
  H.expect.near(H.scale("QuickslotButton"), 1, 0.001, preset .. ": back to 100%")
end

H.test("quickslot scale, dynamic preset: gap and centring preserved", function() case("dynamic") end)
H.test("quickslot scale, static preset: gap and centring preserved", function() case("static") end)
