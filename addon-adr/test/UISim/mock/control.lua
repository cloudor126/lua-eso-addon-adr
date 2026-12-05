-- Control mock: enough of ESO's Control API for layout/visibility verification.
-- Geometry: anchors resolve in the PARENT's local space; a child's size in that space is
-- dims x ownScale (x 1/parentScale when inheritScale is false); screen = local x parentScale.
-- SetScale keeps the anchored point fixed because the anchor constraint is solved with the
-- scaled size (measured in game: a bottom-anchored bar grows upward).
local M = {}
M.version = 0
M.registry = {}

local TOP, LEFT, BOTTOM, RIGHT, CENTER = 1, 2, 4, 8, 128
local function has(point, bit)
  return point ~= nil and (point % (2 * bit)) >= bit
end
local function pointX(p, l, r)
  if has(p, RIGHT) then return r end
  if has(p, LEFT) then return l end
  return (l + r) / 2
end
local function pointY(p, t, b)
  if has(p, BOTTOM) then return b end
  if has(p, TOP) then return t end
  return (t + b) / 2
end

local Control = {}
Control.__index = Control
M.Control = Control

local function bump()
  M.version = M.version + 1
end
M.bump = bump

local function new(name, parent, ctype)
  local c = setmetatable({
    name = name, ctype = ctype, parent = parent, children = {}, handlers = {},
    hidden = false, alpha = 1, scale = 1, inheritScale = true, inheritAlpha = true,
    dims = nil, anchors = {}, draw = { layer = 0, tier = 0, level = 0 }, mouseEnabled = false,
    text = "", enabled = true, movable = false, texture = "",
  }, Control)
  if parent then
    table.insert(parent.children, c)
  end
  if name and name ~= "" then
    M.registry[name] = c
  end
  bump()
  return c
end
M.new = new

-- anchors -------------------------------------------------------------------
function Control:SetAnchor(point, relTo, relPoint, ox, oy)
  ox, oy = ox or 0, oy or 0
  relPoint = relPoint or point
  for _, a in ipairs(self.anchors) do
    if a.point == point then
      a.relTo, a.relPoint, a.ox, a.oy = relTo, relPoint, ox, oy
      bump()
      return
    end
  end
  table.insert(self.anchors, { point = point, relTo = relTo, relPoint = relPoint, ox = ox, oy = oy })
  bump()
end
function Control:SetAnchorFill(target)
  self:ClearAnchors()
  target = target or self.parent
  self.anchors = {
    { point = TOPLEFT, relTo = target, relPoint = TOPLEFT, ox = 0, oy = 0 },
    { point = BOTTOMRIGHT, relTo = target, relPoint = BOTTOMRIGHT, ox = 0, oy = 0 },
  }
  self.dims = nil
  bump()
end
function Control:SetSimpleAnchor(relTo, ox, oy)
  self:SetAnchor(TOPLEFT, relTo, TOPLEFT, ox, oy)
end
function Control:ClearAnchors()
  self.anchors = {}
  bump()
end
function Control:GetNumAnchors()
  return #self.anchors
end
function Control:GetAnchor(i)
  local a = self.anchors[i + 1]
  if not a then return false end
  return true, a.point, a.relTo, a.relPoint, a.ox, a.oy
end

-- dims/scale ---------------------------------------------------------------
function Control:SetDimensions(w, h)
  self.dims = { w, h }
  bump()
end
function Control:SetWidth(w) self.dims = self.dims or { 0, 0 }; self.dims[1] = w; bump() end
function Control:SetHeight(h) self.dims = self.dims or { 0, 0 }; self.dims[2] = h; bump() end
function Control:ClearDimensions() self.dims = nil; bump() end
function Control:SetScale(s) self.scale = s; bump() end
function Control:GetScale()
  local p = self.parent
  local ps = p and p:GetScale() or M.rootScale
  if self.inheritScale then return ps * self.scale end
  return self.scale
end
function Control:SetInheritScale(b) self.inheritScale = b; bump() end
function Control:GetInheritsScale() return self.inheritScale end

function Control:resolveRect()
  if self._v == M.version then return self._rect end
  local parent = self.parent
  local ps = parent and parent:GetScale() or M.rootScale
  local pr = parent and parent:resolveRect() or { l = 0, t = 0, r = M.rootW, b = M.rootH }
  local sizeMult = self.scale * (self.inheritScale and 1 or 1 / ps)
  local w, h
  if self.dims then w, h = self.dims[1] * sizeMult, self.dims[2] * sizeMult end
  local L, R, T, B, CX, CY
  for _, a in ipairs(self.anchors) do
    local rel = a.relTo or parent
    if type(rel) ~= "table" then error(("SIM: control %s anchor relTo is %s (%s)"):format(tostring(self.name), type(rel), tostring(rel))) end
    local rr = rel and rel:resolveRect() or pr
    local rl, rt, rright, rb = (rr.l - pr.l) / ps, (rr.t - pr.t) / ps, (rr.r - pr.l) / ps, (rr.b - pr.t) / ps
    local sx, sy = pointX(a.relPoint, rl, rright) + a.ox, pointY(a.relPoint, rt, rb) + a.oy
    if has(a.point, LEFT) then L = sx elseif has(a.point, RIGHT) then R = sx else CX = sx end
    if has(a.point, TOP) then T = sy elseif has(a.point, BOTTOM) then B = sy else CY = sy end
  end
  local l, t
  w = w or 0
  h = h or 0
  if L and R then l, w = L, R - L
  elseif L then l = L
  elseif R then l = R - w
  elseif CX then l = CX - w / 2
  else l = 0 end
  if T and B then t, h = T, B - T
  elseif T then t = T
  elseif B then t = B - h
  elseif CY then t = CY - h / 2
  else t = 0 end
  local rect = { l = pr.l + l * ps, t = pr.t + t * ps, r = pr.l + (l + w) * ps, b = pr.t + (t + h) * ps,
    w = w * ps, h = h * ps }
  self._v, self._rect = M.version, rect
  return rect
end
function Control:GetDimensions()
  local r = self:resolveRect()
  return r.w, r.h
end
function Control:GetWidth() local w = self:GetDimensions(); return w end
function Control:GetHeight() local _, h = self:GetDimensions(); return h end
function Control:GetLeft() return self:resolveRect().l end
function Control:GetTop() return self:resolveRect().t end
function Control:GetRight() return self:resolveRect().r end
function Control:GetBottom() return self:resolveRect().b end
function Control:GetCenter()
  local r = self:resolveRect()
  return (r.l + r.r) / 2, (r.t + r.b) / 2
end

-- visibility ---------------------------------------------------------------
function Control:SetHidden(h) self.hidden = h and true or false end
function Control:IsHidden() return self.hidden end
function Control:IsControlHidden()
  local c = self
  while c do
    if c.hidden then return true end
    c = c.parent
  end
  return false
end
function Control:SetAlpha(a) self.alpha = a end
function Control:GetAlpha()
  local a = self.alpha
  if self.inheritAlpha and self.parent then a = a * self.parent:GetAlpha() end
  return a
end

-- tree ---------------------------------------------------------------------
function Control:GetParent() return self.parent end
function Control:SetParent(p)
  if self.parent then
    for i, c in ipairs(self.parent.children) do
      if c == self then table.remove(self.parent.children, i) break end
    end
  end
  self.parent = p
  if p then table.insert(p.children, self) end
  bump()
end
function Control:GetNumChildren() return #self.children end
function Control:GetChild(i) return self.children[i + 1] end
function Control:GetName() return self.name or "" end
function Control:GetNamedChild(suffix)
  local full = self.name .. suffix
  for _, c in ipairs(self.children) do
    if c.name == full then return c end
  end
  return nil
end
function Control:InsertChildBefore(child, nextChild)
  for i, c in ipairs(self.children) do
    if c == child then table.remove(self.children, i) break end
  end
  for i, c in ipairs(self.children) do
    if c == nextChild then table.insert(self.children, i, child); bump(); return end
  end
  table.insert(self.children, child)
  bump()
end

-- handlers/misc ------------------------------------------------------------
function Control:SetHandler(name, fn) self.handlers[name] = fn end
function Control:GetHandler(name) return self.handlers[name] end
function Control:Fire(name, ...) if self.handlers[name] then self.handlers[name](self, ...) end end
function Control:SetMouseEnabled(b) self.mouseEnabled = b end
function Control:IsMouseEnabled() return self.mouseEnabled end
function Control:SetMovable(b) self.movable = b end
function Control:SetDrawLayer(v) self.draw.layer = v end
function Control:SetDrawTier(v) self.draw.tier = v end
function Control:SetDrawLevel(v) self.draw.level = v end
function Control:GetDrawLayer() return self.draw.layer end
function Control:GetDrawTier() return self.draw.tier end
function Control:GetDrawLevel() return self.draw.level end
function Control:SetDimensionConstraints() end
function Control:SetResizeToFitDescendents() end
function Control:SetResizeToFitConstrains() end
function Control:SetResizeToFitPadding() end
function Control:SetClampedToScreen() end
function Control:SetHorizontalAlignment() end
function Control:SetVerticalAlignment() end
function Control:SetFont() end
function Control:SetWrapMode() end
function Control:SetText(t) self.text = t end
function Control:GetText() return self.text end
function Control:SetColor(r, g, b, a) self.color = { r, g, b, a } end
function Control:SetAlpha(a) self.alpha = a end
function Control:SetTexture(t) self.texture = t end
function Control:SetTextureCoords() end
function Control:SetDesaturation(d) self.desaturation = d end
function Control:SetBlendMode() end
function Control:SetCenterColor() end
function Control:SetEdgeColor() end
function Control:SetEdgeTexture() end
function Control:SetMinMax() end
function Control:SetValue() end
function Control:SetNormalTexture() end
function Control:SetPressedTexture() end
function Control:SetMouseOverTexture() end
function Control:SetNormalOffset(x, y) self.normalOffset = { x, y } end
function Control:SetPressedOffset(x, y) self.pressedOffset = { x, y } end
function Control:SetNormalFontColor(r, g, b, a) self.normalFontColor = { r, g, b, a } end
function Control:SetPressedFontColor(r, g, b, a) self.pressedFontColor = { r, g, b, a } end
function Control:SetMouseOverFontColor(r, g, b, a) self.mouseOverFontColor = { r, g, b, a } end
function Control:SetDisabledFontColor(r, g, b, a) self.disabledFontColor = { r, g, b, a } end
-- engine behaviour the addon relies on: SetEnabled(true) re-shows a hidden control
function Control:SetEnabled(e)
  self.enabled = e and true or false
  if self.enabled then self.hidden = false end
end
function Control:IsEnabled() return self.enabled end
function Control:SetHiddenForReason() end
function Control:SetInheritAlpha(b) self.inheritAlpha = b end
function Control:GetInheritsAlpha() return self.inheritAlpha end
function Control:SetExcludeFromResizeToFitExtents() end
function Control:GetAnchorCenter() end

-- WINDOW_MANAGER -----------------------------------------------------------
M.WINDOW_MANAGER = {}
WINDOW_MANAGER = M.WINDOW_MANAGER
function M.WINDOW_MANAGER:CreateControl(name, parent, ctype)
  return new(name, parent, ctype)
end
function M.WINDOW_MANAGER:CreateControlFromVirtual(name, parent, template)
  local c = new(name, parent, nil)
  if ApplyTemplateToControl then ApplyTemplateToControl(c, template) end
  return c
end
function M.WINDOW_MANAGER:CreateTopLevelWindow(name)
  return new(name, M.GuiRoot, "TOPLEVEL")
end
function M.WINDOW_MANAGER:SetMouseCursor() end
function M.WINDOW_MANAGER:GetMouseCursor() return 0 end

return M
