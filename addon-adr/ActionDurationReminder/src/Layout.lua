--========================================
--        ActionDurationReminder / Layout
--        动作条布局：整条缩放与位置(键盘/手柄分别保存)、CraftStore 式拖拽衬底、
--        测量归一化助手、翻转动画尺寸修正。设计与全部证据见 docs/bar_layout_scaling.md
--        零耦合(同 MiniBar 模式)：自观察启动/设置变更/平台切换/屏幕尺寸变化；
--        对外只暴露纯函数，不从其他模块接收通知
--========================================
local addon = ActionDurationReminder
local settings = addon.load("Settings#M")
local l = {}
local m = { l = l }

--========================================
--        types
--========================================
---单平台布局设置
---@class adr.layout.PlatformLayout
---@field scale number 整条缩放(原生尺寸的 %)
---@field offsetX number 相对原生锚点位置的屏幕像素偏移(正=右；不随缩放)
---@field offsetY number 相对原生锚点位置的屏幕像素偏移(正=下；不随缩放)

---扩展 adr.settings.SavedVars:本模块持久化字段
---@class adr.settings.SavedVars
---@field barLayout? { keyboard: adr.layout.PlatformLayout, gamepad: adr.layout.PlatformLayout, dragHandle: boolean }
local layoutSavedVarsDefaults = {
  barLayout = {
    keyboard = { scale = 100, offsetX = 0, offsetY = 0 },
    gamepad = { scale = 100, offsetX = 0, offsetY = 0 },
    dragHandle = true,
  },
}

---Layout模块公开表(addon.register("Layout#M"))
---@class adr.layout.M
---@field getLayout? fun(platform?: string): adr.layout.PlatformLayout 当前(或指定)平台的设置表
---@field getScaleOwner? fun(platform?: string): string? "azurah" 或 nil
---@field getPositionOwner? fun(platform?: string): string? "azurah" | "bui" 或 nil
---@field localDims? fun(control: Control): number, number 去掉 scale 的本地尺寸
---@field barScale? fun(): number ZO_ActionBar1 的实时有效缩放(不论谁设置的)
---@field apply? fun()
---@field submenuOption? fun(): table LAM 子菜单项(由 Bar 模块挂进 Bar 组)
---@field debugLines? fun(): string[] /adrbackbar 用的探测行

--========================================
--        l
--========================================
local EVENT_NAME = "ADRLayout"
---原生锚点：BOTTOM→GuiRoot BOTTOM 的 Y 偏移(actionbar.lua KEYBOARD/GAMEPAD_CONSTANTS.anchor)
local NATIVE_ANCHOR_Y = { keyboard = 0, gamepad = -25 }
local SCALE_MIN, SCALE_MAX = 50, 200
local OFFSET_LIMIT = 600
---夹取：整条至少各边留这么多像素在屏内(同 FAB 的 20px 边距)
local SCREEN_MARGIN = 20
---衬底相对动作条包围盒的外扩
local HANDLE_MARGIN = 10

---@type fun(): adr.settings.SavedVars
l.getSavedVars = function()
  return settings.getSavedVars()
end

---@type fun(): string
l.platform = function()
  return IsInGamepadPreferredMode() and "gamepad" or "keyboard"
end

---当前平台(或指定平台)的设置表(ZO_SavedVars 的 CopyDefaults 对嵌套表递归合并，缺字段仍有兜底)
---@type fun(platform?: string): adr.layout.PlatformLayout
l.getLayout = function(platform)
  platform = platform or l.platform()
  local sv = l.getSavedVars()
  if type(sv.barLayout) ~= "table" then
    sv.barLayout = {}
  end
  local p = sv.barLayout[platform]
  if type(p) ~= "table" then
    p = { scale = 100, offsetX = 0, offsetY = 0 }
    sv.barLayout[platform] = p
  end
  p.scale = p.scale or 100
  p.offsetX = p.offsetX or 0
  p.offsetY = p.offsetY or 0
  return p
end

---谁在管缩放：Azurah 解锁模式下动过动作条即同时接管锚点与 scale
---(RecordUserData 总记录 scale；UpdateFrameOptions 一起设置)，故条目存在即接管
---@type fun(platform?: string): string?
l.getScaleOwner = function(platform)
  platform = platform or l.platform()
  if Azurah and type(Azurah.db) == "table" and type(Azurah.db.uiData) == "table" then
    local t = Azurah.db.uiData[platform]
    if type(t) == "table" and t.ZO_ActionBar1 ~= nil then
      return "azurah"
    end
  end
  return nil
end

---谁在管位置：Azurah 同上；BUI 只移动不缩放(BUI.Vars.ZO_ActionBar1 仅在用户
---于移动框架模式保存过才存在，之后每次 OnShow 重断言)
---@type fun(platform?: string): string?
l.getPositionOwner = function(platform)
  platform = platform or l.platform()
  local azurah = l.getScaleOwner(platform)
  if azurah then
    return azurah
  end
  if BUI and type(BUI.Vars) == "table" and BUI.Vars.ZO_ActionBar1 ~= nil then
    return "bui"
  end
  return nil
end

---本地尺寸：GetDimensions 含 scale，而子控件 GetScale 返回含继承的有效值(实测)，
---两者相除即局部尺寸，对任意嵌套深度、任何来源的缩放都成立
---@type fun(control: Control): number, number
l.localDims = function(control)
  local w, h = control:GetDimensions()
  local s = control:GetScale()
  if s and s ~= 0 then
    return w / s, h / s
  end
  return w, h
end

---把偏移夹取到屏内：水平方向整条至少 SCREEN_MARGIN 像素可见；垂直方向底边不越出
---屏幕底、顶边不越出屏幕顶。ZO_ActionBar1 是顶层控件，GetDimensions 即屏幕尺寸
---@type fun(ox: number, oy: number): number, number
l.clampOffsets = function(ox, oy)
  local bar = ZO_ActionBar1
  if not bar then
    return ox, oy
  end
  local gw, gh = GuiRoot:GetWidth(), GuiRoot:GetHeight()
  local w, h = bar:GetDimensions()
  local half = w / 2
  -- 左边缘 = gw/2 - half + ox，右边缘 = gw/2 + half + ox：右边缘 ≥ M、左边缘 ≤ gw - M
  local minX = SCREEN_MARGIN - gw / 2 - half
  local maxX = gw / 2 - SCREEN_MARGIN + half
  local anchorY = NATIVE_ANCHOR_Y[l.platform()]
  local minY = SCREEN_MARGIN + h - gh - anchorY
  local maxY = -anchorY
  ox = math.max(math.min(ox, maxX), minX)
  oy = math.max(math.min(oy, maxY), minY)
  return ox, oy
end

---应用整条缩放与位置。接管成立的项目不碰(Azurah/BUI 会在 OnShow 重断言，争抢无意义)；
---ADR 自己的几何校正一律读实时 scale，所以让位不影响计时显示
---@type fun()
l.apply = function()
  local bar = ZO_ActionBar1
  if not bar then
    return
  end
  local p = l.getLayout()
  if not l.getScaleOwner() then
    local want = p.scale / 100
    if math.abs((bar:GetScale() or 1) - want) > 0.0001 then
      bar:SetScale(want)
    end
  end
  if not l.getPositionOwner() then
    local ox, oy = l.clampOffsets(p.offsetX, p.offsetY)
    p.offsetX, p.offsetY = ox, oy
    bar:ClearAnchors()
    bar:SetAnchor(BOTTOM, GuiRoot, BOTTOM, ox, NATIVE_ANCHOR_Y[l.platform()] + oy)
  end
  l.applySwapTextOffset(l.barScale())
  l.refreshHandle()
end

---切手按钮编号(Button 自带文本)的引擎排版在缩放时漂移(150% 时偏低约 7 本地 px)，
---NormalOffset 只影响文本、不影响环(截图实测)，且作用增益为 s²。三点实测拟合：
---screen_center = 14.5·s + s²·(n − 2.5)(s=1 时恰为原生 17)。令其等于 29·s(居中)得
---n(s) = 2.5 + 14.5/s：100% → 17(原生不变)，150% → 12.2，200% → 9.75。按下态保持 +2
---@type fun(scale: number)
l.applySwapTextOffset = function(scale)
  local bar = ZO_ActionBar1
  local swap = bar and bar:GetNamedChild("WeaponSwap")
  if not swap or not scale or scale == 0 then
    return
  end
  local n = 2.5 + 14.5 / scale
  swap:SetNormalOffset(1, n)
  swap:SetPressedOffset(1, n + 2)
end

---@type fun(): number
l.barScale = function()
  local bar = ZO_ActionBar1
  return bar and bar:GetScale() or 1
end

--========================================
--        拖拽衬底(CraftStore 模式)
--========================================
---首个子节点=树序垫底：条内有鼠标处理的控件(槽/切手钮/快捷栏/克隆行)优先命中，
---只有边缘与空隙落到衬底。alpha 0 而非 hidden(隐藏控件收不到鼠标事件)；
---不用原生 movable(移动的只会是衬底自己)，改为 OnUpdate 每帧按鼠标位移重算偏移
---@type Control?
l.handle = nil
---@type { startX: number, startY: number, offsetX: number, offsetY: number }?
l.dragging = nil

---@type fun(self: Control)
l.onHandleEnter = function(self)
  WINDOW_MANAGER:SetMouseCursor(MOUSE_CURSOR_PAN)
  self:SetAlpha(1)
end

---@type fun(self: Control)
l.onHandleExit = function(self)
  if l.dragging then
    return
  end
  WINDOW_MANAGER:SetMouseCursor(MOUSE_CURSOR_DO_NOT_CARE)
  self:SetAlpha(0)
end

---@type fun(self: Control, mouseButton: number)
l.onHandleDown = function(self, mouseButton)
  if mouseButton ~= 1 or l.getPositionOwner() or not l.handleEnabled() then
    return
  end
  local mx, my = GetUIMousePosition()
  local p = l.getLayout()
  l.dragging = { startX = mx, startY = my, offsetX = p.offsetX, offsetY = p.offsetY }
  self:SetAlpha(1)
  self:SetHandler("OnUpdate", l.onHandleUpdate)
end

---@type fun(self: Control)
l.onHandleUpdate = function(self)
  local d = l.dragging
  if not d then
    self:SetHandler("OnUpdate", nil)
    return
  end
  local mx, my = GetUIMousePosition()
  local p = l.getLayout()
  p.offsetX = d.offsetX + (mx - d.startX)
  p.offsetY = d.offsetY + (my - d.startY)
  l.apply()
end

---@type fun(self: Control, mouseButton: number)
l.onHandleUp = function(self, mouseButton)
  if mouseButton ~= 1 or not l.dragging then
    return
  end
  l.dragging = nil
  self:SetHandler("OnUpdate", nil)
  self:SetAlpha(0)
  WINDOW_MANAGER:SetMouseCursor(MOUSE_CURSOR_DO_NOT_CARE)
  l.refreshMenu()
end

---@type fun(): boolean
l.handleEnabled = function()
  local sv = l.getSavedVars()
  return type(sv.barLayout) ~= "table" or sv.barLayout.dragHandle ~= false
end

---衬底可拖性随设置与接管状态变化(幂等)
---@type fun()
l.refreshHandle = function()
  if not l.handle then
    return
  end
  local enabled = l.handleEnabled() and not l.getPositionOwner()
  l.handle:SetMouseEnabled(enabled)
  if not enabled and not l.dragging then
    l.handle:SetAlpha(0)
  end
end

---@type fun()
l.createHandle = function()
  local bar = ZO_ActionBar1
  if not bar or l.handle then
    return
  end
  local handle = WINDOW_MANAGER:CreateControl("ADRActionBarHandle", bar, CT_BACKDROP)
  local first = bar:GetNamedChild("KeybindBG")
  if first then
    bar:InsertChildBefore(handle, first)
  end
  handle:SetAnchor(TOPLEFT, bar, TOPLEFT, -HANDLE_MARGIN, -HANDLE_MARGIN)
  handle:SetAnchor(BOTTOMRIGHT, bar, BOTTOMRIGHT, HANDLE_MARGIN, HANDLE_MARGIN)
  handle:SetCenterColor(0.45, 0.7, 1, 0.22)
  handle:SetEdgeColor(0.45, 0.7, 1, 0.85)
  handle:SetEdgeTexture("EsoUI/Art/ChatWindow/chat_bg_edge.dds", 256, 256, 3)
  handle:SetAlpha(0)
  handle:SetDrawLayer(DL_BACKGROUND)
  handle:SetDrawTier(0)
  handle:SetDrawLevel(0)
  handle:SetHandler("OnMouseEnter", l.onHandleEnter)
  handle:SetHandler("OnMouseExit", l.onHandleExit)
  handle:SetHandler("OnMouseDown", l.onHandleDown)
  handle:SetHandler("OnMouseUp", l.onHandleUp)
  l.handle = handle
  l.refreshHandle()
end

--========================================
--        翻转动画尺寸修正
--========================================
---原生 ApplySwapAnimationStyle 读 FlipCard 的 GetDimensions(含 scale)写回局部尺寸
---动画，整条缩放后起止尺寸被放大(与 3.171 克隆行同类问题；FAB/Azurah 都替换了它)。
---改为除以有效 scale 写回局部尺寸(Azurah Unlock.lua 同款)；scale=1 时与原生逐位
---等价，故常驻安装。Azurah 若后装同款亦等价
---@type fun(self: table)
l.swapAnimStyle = function(self)
  local timeline = self.hotbarSwapAnimation
  if not timeline or not self.flipCard then
    return
  end
  local width, height = self.flipCard:GetDimensions()
  local scale = self.flipCard:GetScale()
  if scale and scale ~= 0 then
    width, height = width / scale, height / scale
  end
  local first = timeline:GetFirstAnimation()
  local last = timeline:GetLastAnimation()
  first:SetStartAndEndWidth(width, width)
  first:SetStartAndEndHeight(height, 0)
  last:SetStartAndEndWidth(width, width)
  last:SetStartAndEndHeight(0, height)
end

---@type fun()
l.installSwapAnimStyle = function()
  if ActionButton and ActionButton.ApplySwapAnimationStyle ~= l.swapAnimStyle then
    ActionButton.ApplySwapAnimationStyle = l.swapAnimStyle
  end
end

--========================================
--        菜单
--========================================
local PLATFORMS = { "keyboard", "gamepad" }

---@type fun(platform: string): string
l.platformLabel = function(platform)
  return addon.text(platform == "keyboard" and "Keyboard UI" or "Gamepad UI")
end

---接管状态的动态说明(LAM description 在面板刷新时重新调用 text)。键盘/手柄两套
---设置同时显示，接管状态按各自平台分别说明；无接管时给一句中性的用法说明
---@type fun(): string
l.statusText = function()
  local parts = {}
  for i = 1, #PLATFORMS do
    local platform = PLATFORMS[i]
    local owner = l.getPositionOwner(platform)
    if owner == "azurah" then
      local scaleNote = ""
      if platform == l.platform() then
        scaleNote = string.format(addon.text(" (current scale %d%%)"), math.floor(l.barScale() * 100 + 0.5))
      end
      parts[#parts + 1] = l.platformLabel(platform) .. ": "
        .. string.format(addon.text("ADR layout: Azurah is managing the action bar's size and position%s. ADR's timers follow that scale."), scaleNote)
    elseif owner == "bui" then
      parts[#parts + 1] = l.platformLabel(platform) .. ": "
        .. addon.text("ADR layout: BUI is managing the action bar's position. The size setting still applies.")
    end
  end
  if #parts > 0 then
    return table.concat(parts, "\n")
  end
  return addon.text("Size and position of the whole action bar. Keyboard and gamepad UI are configured separately; offsets are screen pixels from the default position.")
end

---拖动/夹取/重置后让滑条与说明行重读 getFunc(LAM 面板刷新机制；刷新整个面板)
---@type fun()
l.refreshMenu = function()
  local control = rawget(_G, "ADRActionBarScaleKeyboard")
  local lam = LibAddonMenu2
  if control and lam and lam.util and lam.util.RequestRefreshIfNeeded then
    lam.util.RequestRefreshIfNeeded(control)
  end
end

---面板打开时对接管状态发一次聊天提示(每种一次/会话，同 BackBar 的 notifyConflict)
---@type table<string, boolean>
l.notified = {}
---@type fun()
l.notifyOwnerOnce = function()
  local owner = l.getPositionOwner()
  if not owner or l.notified[owner] then
    return
  end
  l.notified[owner] = true
  local key = owner == "azurah"
      and "ADR: Azurah is managing the action bar's size and position; ADR's size and position options are disabled."
    or "ADR: BUI is managing the action bar's position; ADR's position options are disabled."
  d("[ADR] " .. addon.text(key))
end

---单个平台的设置块：头部 + 缩放 + X/Y 偏移 + 重置。编辑非当前平台的值只落盘，
---切到该平台时由 apply() 生效
---@type fun(platform: string): table
l.platformOptions = function(platform)
  local text = addon.text
  local suffix = platform == "keyboard" and "Keyboard" or "Gamepad"
  local isCurrent = function()
    return platform == l.platform()
  end
  local scaleOwner = function()
    return l.getScaleOwner(platform) ~= nil
  end
  local positionOwner = function()
    return l.getPositionOwner(platform) ~= nil
  end
  local afterChange = function()
    if isCurrent() then
      l.apply()
    end
    l.refreshMenu()
  end
  return {
    {
      type = "header",
      name = l.platformLabel(platform),
    },
    {
      type = "slider",
      reference = "ADRActionBarScale" .. suffix,
      name = text("Action Bar Scale"),
      tooltip = text("Size of the whole action bar as a percentage of its default size"),
      min = SCALE_MIN,
      max = SCALE_MAX,
      step = 5,
      getFunc = function()
        return l.getLayout(platform).scale
      end,
      setFunc = function(value)
        l.getLayout(platform).scale = value
        afterChange()
      end,
      width = "full",
      default = 100,
      disabled = scaleOwner,
    },
    {
      type = "slider",
      reference = "ADRActionBarOffsetX" .. suffix,
      name = text("Horizontal Offset"),
      tooltip = text("Offset from the default position in screen pixels; positive values move the bar to the right"),
      min = -OFFSET_LIMIT,
      max = OFFSET_LIMIT,
      step = 1,
      getFunc = function()
        return l.getLayout(platform).offsetX
      end,
      setFunc = function(value)
        l.getLayout(platform).offsetX = value
        afterChange()
      end,
      width = "half",
      default = 0,
      disabled = positionOwner,
    },
    {
      type = "slider",
      reference = "ADRActionBarOffsetY" .. suffix,
      name = text("Vertical Offset"),
      tooltip = text("Offset from the default position in screen pixels; positive values move the bar down"),
      min = -OFFSET_LIMIT,
      max = OFFSET_LIMIT,
      step = 1,
      getFunc = function()
        return l.getLayout(platform).offsetY
      end,
      setFunc = function(value)
        l.getLayout(platform).offsetY = value
        afterChange()
      end,
      width = "half",
      default = 0,
      disabled = positionOwner,
    },
    {
      type = "button",
      name = text("Reset Position"),
      tooltip = text("Reset the action bar position back to the default"),
      width = "full",
      disabled = positionOwner,
      func = function()
        local p = l.getLayout(platform)
        p.offsetX, p.offsetY = 0, 0
        afterChange()
      end,
    },
  }
end

---@type fun(): table
l.submenuOption = function()
  local text = addon.text
  local controls = {
    {
      type = "description",
      reference = "ADRActionBarStatus",
      text = l.statusText,
      width = "full",
    },
    {
      type = "checkbox",
      name = text("Enable Drag Handle"),
      tooltip = text("Show a handle around the action bar when the mouse approaches its edge; drag it to move the bar"),
      getFunc = function()
        return l.handleEnabled()
      end,
      setFunc = function(value)
        l.getSavedVars().barLayout.dragHandle = value
        l.refreshHandle()
      end,
      width = "full",
      default = true,
      disabled = function()
        return l.getPositionOwner() ~= nil
      end,
    },
  }
  for i = 1, #PLATFORMS do
    local block = l.platformOptions(PLATFORMS[i])
    for j = 1, #block do
      controls[#controls + 1] = block[j]
    end
  end
  return { type = "submenu", name = text("Action Bar"), controls = controls }
end
--========================================
--        诊断
--========================================
local function fmt(v)
  return v and string.format("%.2f", v) or "?"
end

---@type fun(): string[]
l.debugLines = function()
  local bar = ZO_ActionBar1
  if not bar then
    return { "[ADR] layout: ZO_ActionBar1 missing" }
  end
  local p = l.getLayout()
  local swap = bar:GetNamedChild("WeaponSwap")
  local b3 = ZO_ActionBar_GetButton(3)
  local slot3 = b3 and b3.slot
  local valid, _, relTo, relPt, ax, ay = bar:GetAnchor(0)
  local localW = swap and fmt((l.localDims(swap))) or "?"
  local lines = {}
  lines[#lines + 1] = string.format(
    "[ADR] layout: platform=%s set=%d%%/%d,%d barScale=%s slot3Scale=%s swapW=%s(local %s) "
      .. "anchor=%s relTo=%s/%s off=%s,%s owners=scale:%s pos:%s handle=%s/%s swapTextOff=%s",
    l.platform(), p.scale, p.offsetX, p.offsetY, fmt(bar:GetScale()),
    slot3 and fmt(slot3:GetScale()) or "?", swap and fmt(swap:GetWidth()) or "?", localW,
    tostring(valid), tostring(relTo == GuiRoot), tostring(relPt), fmt(ax), fmt(ay),
    tostring(l.getScaleOwner()), tostring(l.getPositionOwner()),
    tostring(l.handle ~= nil), l.handle and tostring(l.handle:IsMouseEnabled()) or "?",
    fmt(2.5 + 14.5 / (bar:GetScale() or 1)))
  if b3 and b3.hotbarSwapAnimation and b3.flipCard then
    local w = b3.flipCard:GetWidth()
    lines[#lines + 1] = string.format(
      "[ADR] layout: slot3 flipcard screenW=%s scale=%s (anim uses local W=%s; swap weapons at 150%% to eyeball)",
      fmt(w), fmt(b3.flipCard:GetScale()), fmt((l.localDims(b3.flipCard))))
  end
  return lines
end

--========================================
--        start
--========================================
---@type fun()
l.onStart = function()
  l.installSwapAnimStyle()
  local EM = EVENT_MANAGER
  EM:RegisterForEvent(EVENT_NAME, EVENT_PLAYER_ACTIVATED, function()
    l.createHandle()
    l.apply()
  end)
  EM:RegisterForEvent(EVENT_NAME, EVENT_SCREEN_RESIZED, function()
    l.apply()
  end)
  -- 平台切换：原生 ApplyStyle(先注册)重锚后，这里按新平台的设置重放(创建时也立即执行一次)
  if ZO_PlatformStyle then
    ZO_PlatformStyle:New(function()
      l.apply()
    end)
  end
  if CALLBACK_MANAGER then
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelOpened", function(panel)
      if panel and panel.GetName and panel:GetName() == "ADRAddonOptions" then
        l.notifyOwnerOnce()
      end
    end)
  end
end

--========================================
--        m
--========================================
m.getLayout = l.getLayout
m.getScaleOwner = l.getScaleOwner
m.getPositionOwner = l.getPositionOwner
m.localDims = l.localDims
m.barScale = l.barScale
m.apply = l.apply
m.submenuOption = l.submenuOption
m.debugLines = l.debugLines

--========================================
--        register
--========================================
addon.register("Layout#M", m)
addon.register("Layout", m)
addon.extend(settings.EXTKEY_ADD_DEFAULTS, function()
  settings.addDefaults(layoutSavedVarsDefaults)
end)
addon.hookStart(l.onStart)
