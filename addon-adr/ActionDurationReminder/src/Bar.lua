--========================================
--        vars
--========================================
---@type adr.addon.M
local addon = ActionDurationReminder
---@type adr.settings.M
local settings = addon.load("Settings#M")
---@type adr.core.M
local core = addon.load("Core#M")
---@type adr.views.M
local views = addon.load("Views#M")
---@type adr.models.M
local models = addon.load("Models#M")
---@type adr.backbar.M
local backBar = addon.load("BackBar#M")
local layout = addon.load("Layout#M")
local l = {}
---@type adr.bar.M
local m = { l = l }

--========================================
--        types
--========================================
---Bar模块公开表(addon.register("Bar#M"))，当前无导出成员
---@class adr.bar.M
---@field getMainWidget? fun(slotNum: number)

---扩展 adr.settings.SavedVars:本模块持久化字段,与下方 defaults 一一对应
---@class adr.settings.SavedVars
---@field barEnabled? boolean
---@field barPreset? string
---@field barShowShiftScalePercent? number
---@field barShowInQuickslot? boolean
---@field barShiftOffsetX? number
---@field barShiftOffsetY? number
---@field barCooldownVisible? boolean
---@field barCooldownColor? number[]
---@field barCooldownEndingColor? number[]
---@field barCooldownEndingSeconds? number
---@field barCooldownOpacity? number
---@field barCooldownThickness? number
---@field barLabelEnabled? boolean
---@field barLabelColor? number[]
---@field barLabelEndingColor? number[]
---@field barLabelFontName? string
---@field barLabelFontSize? number
---@field barLabelFontStyle? string
---@field barLabelYOffset? number
---@field barLabelYOffsetInShift? number
---@field barLabelIgnoreDecimal? boolean
---@field barLabelIgnoreDeciamlThreshold? number
---@field barLowPriorityLabelColor? number[]
---@field barStackLabelEnabled? boolean
---@field barStackLabelColor? number[]
---@field barStackLabelFontName? string
---@field barStackLabelFontSize? number
---@field barStackLabelFontStyle? string
---@field barStackLabelYOffset? number
---@field barStackLabelYOffsetInShift? number
---@field barProgressVisible? boolean
---@field barProgressColor? number[]
---@field barProgressOpacity? number
---@field barProgressDirection? string
---@type adr.settings.SavedVars
local barSavedVarsDefaults = {
  barEnabled = true,
  barPreset = "dynamic",
  barShowShiftScalePercent = 100,
  barShowInQuickslot = false,
  barShiftOffsetX = 0,
  barShiftOffsetY = 0,
  barLabelEnabled = true,
  barLabelFontName = "BOLD_FONT",
  barLabelFontSize = 18,
  barLabelFontStyle = "thick-outline",
  barLabelYOffset = 0,
  barLabelYOffsetInShift = 0,
  barLabelIgnoreDecimal = true,
  barLabelIgnoreDeciamlThreshold = 10,
  barStackLabelEnabled = true,
  barStackLabelYOffset = 0,
  barStackLabelYOffsetInShift = 0,
  barStackLabelFontName = "BOLD_FONT",
  barStackLabelFontSize = 18,
  barStackLabelFontStyle = "thick-outline",
  barCooldownVisible = true,
  barCooldownColor = { 1, 1, 0 },
  barCooldownEndingSeconds = 1,
  barCooldownEndingColor = { 1, 0, 0 },
  barCooldownOpacity = 100,
  barCooldownThickness = 2,
  barProgressVisible = false,
  barProgressColor = { 0.2, 0.2, 0.2 },
  barProgressOpacity = 80,
  barProgressDirection = "horizontal", -- "horizontal" or "vertical"
  barLowPriorityLabelColor = { 0.6, 0.6, 0.6 }, -- gray for low priority effects
  barLabelColor = { 1, 1, 1 }, -- white for normal label
  barLabelEndingColor = { 1, 0, 0 }, -- same as line ending color by default
  barStackLabelColor = { 1, 1, 1 }, -- white for normal stack label
}

--========================================
--        l
--========================================
---@type BackdropControl
l.shiftBarFrame = nil
---@type table<number, adr.views.Widget>
l.mainBarWidgetMap = {}
---@type adr.views.Widget
l.quickslotWidget = nil
---@type adr.models.Action
l.quickslotFakeAction = nil
---@type table<number, adr.views.Widget>
l.shiftedBarWidgetMap = {}
---@type table<number, adr.views.Widget>
l.appendedBarWidgetMap = {}

---shift控件回收站：slotNum -> {texture=, native=}；预设/模式切换时隐藏的控件
---进入回收站而非丢弃，下次需要同类型时复用，避免反复切换累积隐藏控件
---@type table<number, table<string, adr.views.Widget>>
l.shiftedWidgetFreelist = {}

---@type fun(slotNum: number, widget: adr.views.Widget)
l.stashShiftedWidget = function(slotNum, widget)
  local bucket = l.shiftedWidgetFreelist[slotNum]
  if not bucket then
    bucket = {}
    l.shiftedWidgetFreelist[slotNum] = bucket
  end
  bucket[widget.backdrop and "texture" or "native"] = widget
end

---@type fun(slotNum: number, wantNative: boolean, desiredSlot?: Control): adr.views.Widget|nil
l.takeShiftedWidget = function(slotNum, wantNative, desiredSlot)
  local bucket = l.shiftedWidgetFreelist[slotNum]
  if not bucket then
    return nil
  end
  local key = wantNative and "native" or "texture"
  local widget = bucket[key]
  if widget then
    bucket[key] = nil
    -- 父控件校验：native 控件挂在哪组克隆取决于模式(动态=D组/静态=twin组)，
    -- 归还挂在错误组(如静态切回动态时挂在已隐藏 twin 上)的控件=隐形标签，直接废弃
    if desiredSlot and widget.slot ~= desiredSlot then
      widget:hide()
      return nil
    end
    -- 复用时重应用当前样式(回收期间可能改过字体/颜色设置)
    views.updateWidgetFont(widget)
    views.updateWidgetLabelYOffset(widget)
    views.updateWidgetStackLabelYOffset(widget)
    views.updateWidgetCooldown(widget)
  end
  return widget
end

---@type fun(): adr.settings.SavedVars
l.getSavedVars = function()
  return settings.getSavedVars()
end

---经典预设（贴图渲染的第二行，仅显示带计时的技能）
---@type fun(): boolean
l.isClassicPreset = function()
  return l.getSavedVars().barPreset == "classic"
end

---浮动条位置相关选项适用的预设：经典(贴图行)/动态(克隆行)吃 X/Y 偏移；
---静态双行/仅主条/迷你行(位置纯原生)不适用(菜单置灰)。后续新增预设在此登记
l.isShiftRowMovable = function()
  local p = l.getSavedVars().barPreset
  return p == "classic" or p == "dynamic"
end

---预设值单一真源：下拉菜单 choicesValues 与启动校验共用，
---新增预设只改这一处(否则校验会把新值当非法值重置回默认——v3.172 实现过
---mini/mainonly 被 startup 校验吞回 dynamic 的 bug)
local PRESET_VALUES = { "classic", "dynamic", "static", "mini", "mainonly" }

---@type fun(): boolean
local function isValidPreset(v)
  for i = 1, #PRESET_VALUES do
    if PRESET_VALUES[i] == v then
      return true
    end
  end
  return false
end

---启动迁移：旧版 barShowShift/barShowShiftFully → barPreset（只跑一次，迁移后删除旧键）
addon.hookStart(function()
  local sv = l.getSavedVars()
  --旧字段一次性迁移(字段已从类定义移除，访问需临时关闭诊断)
  ---@diagnostic disable: undefined-field, inject-field
  if sv.barShowShift ~= nil or sv.barShowShiftFully ~= nil then
    if sv.barShowShift ~= false and sv.barShowShiftFully then
      sv.barPreset = "dynamic"
    else
      sv.barPreset = "classic"
    end
    sv.barShowShift = nil
    sv.barShowShiftFully = nil
  end
  ---@diagnostic enable: undefined-field, inject-field
  -- 非法值重置为默认(如下拉框写入过本地化文本)
  if not isValidPreset(sv.barPreset) then
    sv.barPreset = barSavedVarsDefaults.barPreset
  end
end)

---@type fun()
l.hideWidgets = function()
  for key, var in pairs(l.mainBarWidgetMap) do
    var:hide()
  end
  for key, var in pairs(l.shiftedBarWidgetMap) do
    var:hide()
  end
  for key, var in pairs(l.appendedBarWidgetMap) do
    var:hide()
  end
end

---@type fun()
l.onCoreUpdate = function()
  if not l.getSavedVars().barEnabled then
    return
  end
  local now = GetGameTimeMilliseconds()
  ---@type table<number, adr.models.Action>
  local showedActionMap = {}
  local hotbarCategory = GetActiveHotbarCategory()
  -- 1. show in action bar widgets
  -- 静态双克隆行接管时，主条(激活条)计时标签重定向到激活克隆行(原生槽已隐藏)；
  -- 换武器后激活集互换，旧控件挂在旧集上一并清洗重建(标签+冷却线随之落位新集)
  local staticEngaged = backBar.isStaticNativeHidden()
  for slotNum = 3, 8 do
    ---@type adr.views.Widget|nil
    local widget = l.mainBarWidgetMap[slotNum]
    if
      widget
      and (
        widget.nativeMode ~= staticEngaged
        or (staticEngaged and widget.slot ~= backBar.getActiveSlotControl(slotNum))
      )
    then
      widget:hide()
      widget = nil
      l.mainBarWidgetMap[slotNum] = nil
    end
    local abilityId = GetSlotBoundId(slotNum, hotbarCategory)
    if GetSlotType(slotNum, hotbarCategory) == ACTION_TYPE_CRAFTED_ABILITY then
      abilityId = GetAbilityIdForCraftedAbilityId(abilityId)
    end
    local action = core.getActionBySlot(hotbarCategory, slotNum)
    if
      action
      -- check this position action
      and not action:matchesAbilityIcon(GetSlotTexture(slotNum))
      and not action:matchesAbilityName(models.patchAbilityName(GetSlotName(slotNum)))
    then
      action = nil
    end
    if not action then
      action = core.getActionByAbilityId(abilityId)
    end
    if action then
      action.flags.isShifted = false
      showedActionMap[action.ability.id] = action
      showedActionMap[abilityId] = action
      if not widget then
        widget = views.newWidget(slotNum, false, nil, staticEngaged and backBar.getActiveSlotControl(slotNum) or nil)
        l.mainBarWidgetMap[slotNum] = widget
      end
      widget:updateWithAction(action, now)
    elseif widget then
      widget:hide()
    end
  end
  -- 2. clean shift and extend widgets
  for key, var in pairs(l.shiftedBarWidgetMap) do
    local widget = var --Views#Widget
    widget:hide()
  end
  for key, var in pairs(l.appendedBarWidgetMap) do
    local widget = var --Views#Widget
    widget:hide()
  end
  -- 3. show quickslot
  if l.getSavedVars().barShowInQuickslot then
    local remain, duration, global = GetSlotCooldownInfo(GetCurrentQuickslot(), HOTBAR_CATEGORY_QUICKSLOT_WHEEL)
    if remain > 0 and not global then
      if not l.quickslotWidget then
        l.quickslotWidget = views.newWidget(9, false)
      end
      if not l.quickslotFakeAction then
        l.quickslotFakeAction = models.newAction(3, 0)
      end
      l.quickslotFakeAction.startTime = now + remain - duration
      l.quickslotFakeAction.duration = duration
      l.quickslotFakeAction.endTime = now + remain
      l.quickslotWidget:updateWithAction(l.quickslotFakeAction, now)
    elseif l.quickslotWidget then
      l.quickslotWidget:hide()
    end
  end
  -- Main Bar Only / Mini Row 预设：不走 ADR 计时器的第二行渲染。
  -- mainonly 无第二行；mini 由 MiniBar 模块自驱(Core action 数据源，
  -- 与 Bar/BackBar 零相互引用)。
  -- 第 2 步已隐藏全部 shift 控件，此处直接返回不再重建
  local preset = l.getSavedVars().barPreset
  if preset == "mainonly" or preset == "mini" then
    return
  end
  -- 4. prepare to show shift and extend
  -- 克隆行可用性(存在、已同步非激活条、非 Oakensoul)；不可用时退回贴图行。
  -- 克隆行可用时贴图 shift 控件一律淘汰(含 classic：所有槽位动作已上克隆槽，
  -- 防止 Oakensoul 期间残留 visible 的贴图图标)
  local nativeUsable = backBar.isRowUsable()
  local classicHybrid = backBar.isActive() and backBar.isClassicMode()
  for slotNum, widget in pairs(l.shiftedBarWidgetMap) do
    local isTexture = widget.backdrop ~= nil
    if isTexture and nativeUsable then
      widget:hide()
      l.stashShiftedWidget(slotNum, widget)
      l.shiftedBarWidgetMap[slotNum] = nil
    elseif not isTexture and not nativeUsable then
      widget:hide()
      l.stashShiftedWidget(slotNum, widget)
      l.shiftedBarWidgetMap[slotNum] = nil
    end
  end
  ---@type table<number, adr.models.Action>
  local toShowActionMap = {}
  ---@type number[]
  local toShowIdList = {}
  for id, action in pairs(core.getIdActionMap()) do
    if not showedActionMap[id]
      -- 只保留一个大招：第二行没有大招槽，其动作不进浮动行
      and not (action.slotNum == 8 and backBar.isUltSingle()) then
      -- filter removed long-stack action (but keep actions with stackEffect)
      local stackEffect = action:getStackEffect()
      local stackCount = stackEffect and stackEffect.stackCount or 0
      if
        #action.effectList == 0
        and stackCount > 0
        and action.hotbarCategory == hotbarCategory
        and not action.showCrux
      then
        action.stackEffect = nil
      end
      -- collect
      action.flags.shifted = true
      toShowActionMap[id] = action
      toShowIdList[#toShowIdList + 1] = id
    end
  end
  -- 4.1 sort later actions show first
  -- 所有槽位动作的计时都骑克隆按钮(标签为克隆槽子控件，任意缩放下天然对齐)；
  -- 仅克隆行不可用(Oakensoul等)时回退贴图行
  local nativeVisibleMap = {}
  if #toShowIdList > 0 then
    table.sort(toShowIdList, function(id1, id2)
      return toShowActionMap[id1]:getStartTime() > toShowActionMap[id2]:getStartTime()
    end)
    local appendIndex = 0
    for i = 1, #toShowIdList do
      local id = toShowIdList[i]
      local action = toShowActionMap[id]
      local slotNum = action.slotNum
      local inAppend = false
      local wantNative = nativeUsable
      local widget = l.shiftedBarWidgetMap[slotNum]
      if
        widget
        and (
          (widget.backdrop ~= nil) ~= wantNative
          or (wantNative and widget.slot ~= backBar.getSlotControl(slotNum))
        )
      then
        widget:hide()
        l.stashShiftedWidget(slotNum, widget)
        l.shiftedBarWidgetMap[slotNum] = nil
        widget = nil
      end
      if inAppend or (widget and widget.visible) then
        appendIndex = appendIndex + 1
        widget = l.appendedBarWidgetMap[appendIndex]
        if not widget then
          widget = views.newWidget(8, true, appendIndex)
          l.appendedBarWidgetMap[appendIndex] = widget
        end
      elseif not widget then
        local nativeSlot = wantNative and backBar.getSlotControl(slotNum) or nil
        local desiredSlot = nativeSlot or ZO_ActionBar_GetButton(slotNum).slot
        widget = l.takeShiftedWidget(slotNum, wantNative, desiredSlot)
          or views.newWidget(slotNum, true, nil, nativeSlot)
        l.shiftedBarWidgetMap[slotNum] = widget
      end
      if wantNative then
        nativeVisibleMap[slotNum] = true
      end
      widget:updateWithAction(action, now)
      if widget.backdrop then
        widget.backdrop:SetDimensions(views.getSlotBaseSize(), views.getSlotBaseSize())
      end
    end
  end
  -- 经典模式按可见集控制克隆槽；全克隆模式恒全部显示
  if backBar.isActive() then
    backBar.setSlotsVisible(classicHybrid and nativeVisibleMap or nil)
  end
  -- 4.2 show fully (texture fallback when the native clone row failed to activate)
  if not nativeUsable and backBar.getEffectivePreset() ~= "classic" then
    local withOakensoul = GetItemLinkIcon(GetItemLink(BAG_WORN, EQUIP_SLOT_RING1)):find("oakensoul")
      or GetItemLinkIcon(GetItemLink(BAG_WORN, EQUIP_SLOT_RING2)):find("oakensoul")
    if not withOakensoul then
      for slotNum = 3, 8 do
        if not (slotNum == 8 and backBar.isUltSingle()) then
          local widget = l.shiftedBarWidgetMap[slotNum]
          if not widget then
            widget = views.newWidget(slotNum, true)
            widget:hide()
            l.shiftedBarWidgetMap[slotNum] = widget
          end
          if not widget.visible then
            widget:updateWithSlot(slotNum)
            widget.backdrop:SetDimensions(views.getSlotBaseSize(), views.getSlotBaseSize())
          end
        end
      end
    end
  end
end

---@type fun()
l.openShiftBarFrame = function()
  local slot3 = ZO_ActionBar_GetButton(3).slot -- Control#Control
  local slot7 = ZO_ActionBar_GetButton(7).slot -- Control#Control
  if not l.shiftBarFrame then
    local width = slot7:GetRight() - slot3:GetLeft()
    local _, height = slot7:GetDimensions()
    -- Create frame as TopLevelWindow for proper mouse handling
    l.shiftBarFrame = WINDOW_MANAGER:CreateTopLevelWindow()
    l.shiftBarFrame:SetDimensions(width, height)
    l.shiftBarFrame:SetMouseEnabled(true)
    l.shiftBarFrame:SetMovable(true)
    l.shiftBarFrame:SetDrawLayer(DL_OVERLAY)
    l.shiftBarFrame:SetHandler("OnMoveStop", function()
      local left = l.shiftBarFrame:GetLeft()
      local bottom = l.shiftBarFrame:GetBottom()
      local slotLeft = slot3:GetLeft()
      local slotTop = slot3:GetTop()
      -- only save when slot3 reports a valid (laid out) position, e.g. skip while
      -- the action bar fragment is hidden, otherwise absolute garbage gets saved
      if slotLeft and slotTop and slotLeft > 0 and slotTop > 0 then
        l.getSavedVars().barShiftOffsetX = left - slotLeft
        l.getSavedVars().barShiftOffsetY = bottom - slotTop
        l.updateWidgets(views.updateWidgetShiftOffset)
        -- 动态/经典预设下同步克隆行锚(两者都吃 X/Y 偏移)
        if backBar.refreshShiftRow then
          backBar.refreshShiftRow()
        end
      end
      zo_callLater(function()
        SetGameCameraUIMode(true)
      end, 10)
    end)
    -- Add backdrop as child of frame
    local backdrop = WINDOW_MANAGER:CreateControl(nil, l.shiftBarFrame, CT_BACKDROP)
    backdrop:SetAnchor(TOPLEFT)
    backdrop:SetAnchor(BOTTOMRIGHT)
    backdrop:SetCenterColor(0.2, 0.2, 0.2, 0.6)
    backdrop:SetEdgeTexture("/esoui/art/chatwindow/chat_bg_edge.dds", 256, 256, 32)
    backdrop:SetDrawLayer(DL_OVERLAY)
    backdrop:SetDrawLevel(0)
    local label = WINDOW_MANAGER:CreateControl(nil, l.shiftBarFrame, CT_LABEL) --LabelControl#LabelControl
    label:SetFont("$(MEDIUM_FONT)|$(KB_18)|soft-shadow-thin")
    label:SetColor(1, 1, 1)
    label:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
    label:SetVerticalAlignment(TEXT_ALIGN_CENTER)
    label:SetAnchor(CENTER)
    label:SetDrawLayer(DL_OVERLAY)
    label:SetDrawLevel(1)
    label:SetText(addon.text("ADR Shift Bar Frame"))
    -- Close button as a top-level window so it receives mouse events independently
    local closeBtn = WINDOW_MANAGER:CreateTopLevelWindow()
    closeBtn:SetDimensions(32, 32)
    closeBtn:SetDrawLayer(DL_OVERLAY)
    closeBtn:SetMouseEnabled(true)
    closeBtn:SetMovable(false)
    closeBtn.parentFrame = l.shiftBarFrame -- reference for handler
    -- Use a texture for visual
    local closeTexture = closeBtn:CreateControl(nil, CT_TEXTURE)
    closeTexture:SetAnchor(CENTER)
    closeTexture:SetDimensions(24, 24)
    closeTexture:SetTexture("/esoui/art/buttons/closebutton_disabled.dds")
    closeTexture:SetDrawLayer(DL_OVERLAY)
    closeBtn.texture = closeTexture
    -- Mouse handlers
    closeBtn:SetHandler("OnMouseEnter", function()
      closeTexture:SetTexture("/esoui/art/buttons/closebutton_up.dds")
    end)
    closeBtn:SetHandler("OnMouseExit", function()
      closeTexture:SetTexture("/esoui/art/buttons/closebutton_disabled.dds")
    end)
    closeBtn:SetHandler("OnMouseDown", function()
      closeTexture:SetTexture("/esoui/art/buttons/closebutton_down.dds")
    end)
    closeBtn:SetHandler("OnMouseUp", function(self, button)
      if button == 1 then
        self.parentFrame:SetHidden(true)
        self:SetHidden(true)
        -- 恢复克隆行显示(在新位置)
        if backBar.setShiftRowHidden then
          backBar.setShiftRowHidden(false)
        end
      end
    end)
    l.shiftBarCloseBtn = closeBtn
    -- Store reference for position calculation
    l.shiftBarSlot3 = slot3
  end
  l.shiftBarFrame:SetHidden(false)
  -- 槽位边框预览：按原生槽位实际几何画同款框(abilityframe64_up.dds，
  -- 与贴图行同款艺术)，拖拽时所见即所得
  l.shiftBarSlotBorders = l.shiftBarSlotBorders or {}
  for slotNum = 3, 8 do
    local border = l.shiftBarSlotBorders[slotNum]
    if not border then
      border = WINDOW_MANAGER:CreateControl(nil, l.shiftBarFrame, CT_TEXTURE)
      border:SetTexture("esoui/art/actionbar/abilityframe64_up.dds")
      l.shiftBarSlotBorders[slotNum] = border
    end
    local s = ZO_ActionBar_GetButton(slotNum).slot
    local x = s:GetLeft() - slot3:GetLeft()
    local y = s:GetTop() - slot3:GetTop()
    local w = s:GetWidth()
    border:ClearAnchors()
    border:SetAnchor(TOPLEFT, l.shiftBarFrame, TOPLEFT, x, y)
    border:SetDimensions(w, w)
    border:SetHidden(false)
  end
  -- 拖拽期间隐藏克隆行(会遮盖框架且拦截鼠标)；关闭框架时恢复
  if backBar.setShiftRowHidden then
    backBar.setShiftRowHidden(true)
  end
  l.shiftBarFrame:ClearAnchors()
  -- U51 engine regression: dragging a movable control whose anchor targets a
  -- non-GuiRoot control (like slot3) computes new anchor offsets in absolute
  -- screen space, teleporting the frame off screen on the first grab
  -- (position becomes roughly slot3 + slot3). Anchor to GuiRoot (origin 0,0,
  -- the same space the drag math uses) with absolute offsets converted from
  -- slot3's live position instead.
  local baseX = l.shiftBarSlot3:GetLeft()
  local baseY = l.shiftBarSlot3:GetTop()
  if baseX and baseY and baseX > 0 and baseY > 0 then
    l.shiftBarFrame:SetAnchor(
      BOTTOMLEFT,
      GuiRoot,
      TOPLEFT,
      baseX + l.getSavedVars().barShiftOffsetX,
      baseY + l.getSavedVars().barShiftOffsetY
    )
  else
    -- slot3 not laid out yet (action bar hidden): fall back to relative anchor
    l.shiftBarFrame:SetAnchor(
      BOTTOMLEFT,
      l.shiftBarSlot3,
      TOPLEFT,
      l.getSavedVars().barShiftOffsetX,
      l.getSavedVars().barShiftOffsetY
    )
  end
  -- Position close button relative to frame
  l.shiftBarCloseBtn:ClearAnchors()
  l.shiftBarCloseBtn:SetAnchor(TOPRIGHT, l.shiftBarFrame, TOPRIGHT, 4, -4)
  l.shiftBarCloseBtn:SetHidden(false)
end

---@type fun(func: fun(widget: adr.views.Widget))
l.updateWidgets = function(func)
  for _, widget in pairs(l.mainBarWidgetMap) do
    func(widget)
  end
  for _, widget in pairs(l.shiftedBarWidgetMap) do
    func(widget)
  end
  for _, widget in pairs(l.appendedBarWidgetMap) do
    func(widget)
  end
end

--========================================
--        m
--========================================

--========================================
--        register
--========================================
---供诊断(/adrbackbar)读取主条 widget
---@type fun(slotNum: number): adr.views.Widget|nil
m.getMainWidget = function(slotNum)
  return l.mainBarWidgetMap[slotNum]
end

addon.register("Bar#M", m)

addon.register("Bar", m)

addon.extend(settings.EXTKEY_ADD_DEFAULTS, function()
  settings.addDefaults(barSavedVarsDefaults)
end)

addon.extend(core.EXTKEY_UPDATE, l.onCoreUpdate)

-- Shift bar vs native slot frame layering differs per mode (keyboard frame =
-- Button state texture; gamepad frame = slot "Backdrop" child control at
-- DL_BACKGROUND/0), and shift widgets are cached across mode switches, so the
-- shift bar layering must be re-applied when the UI mode changes.
-- ZO_PlatformStyle applies the callback immediately on creation and again on
-- EVENT_GAMEPAD_PREFERRED_MODE_CHANGED.
if ZO_PlatformStyle then
  ZO_PlatformStyle:New(function()
    l.updateWidgets(views.updateWidgetShiftLayering)
  end)
end

addon.extend(settings.EXTKEY_ADD_MENUS, function()
  local text = addon.text
  local barMenu = {
    type = "submenu",
    name = text("Bar"),
    controls = {
      {
        type = "checkbox",
        name = text("Enable Timer Bars"),
        tooltip = text("Display countdown bars on your action bar slots"),
        getFunc = function()
          return l.getSavedVars().barEnabled
        end,
        setFunc = function(value)
          l.getSavedVars().barEnabled = value
          if not value then
            l.hideWidgets()
          end
        end,
        width = "full",
        default = barSavedVarsDefaults.barEnabled,
      },
      {
        type = "dropdown",
        name = text("Bar Style Preset"),
        tooltip = text("Choose the overall look of your bars"),
        choices = {
          text("Classic - Timer Icons"),
          text("Dynamic Double Bar"),
          text("Static Double Bar"),
          text("Mini Row"),
          text("Main Bar Only"),
        },
        choicesValues = PRESET_VALUES,
        getFunc = function()
          return l.getSavedVars().barPreset
        end,
        setFunc = function(value)
          l.getSavedVars().barPreset = value
          backBar.updateLayout()
        end,
        width = "full",
        default = barSavedVarsDefaults.barPreset,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "checkbox",
        name = text("Track Quickslot Item"),
        tooltip = text("Show timer for your equipped quickslot item"),
        getFunc = function()
          return l.getSavedVars().barShowInQuickslot
        end,
        setFunc = function(value)
          l.getSavedVars().barShowInQuickslot = value
        end,
        width = "full",
        default = barSavedVarsDefaults.barShowInQuickslot,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "submenu",
        name = text("Shift Bar"),
        disabled = function()
          -- Main Bar Only 无第二行，整个子菜单置灰
          return not l.getSavedVars().barEnabled or l.getSavedVars().barPreset == "mainonly"
        end,
        controls = {
          {
            type = "slider",
            name = text("Shift Bar Icon Opacity"),
            tooltip = text("Opacity of the shift bar icons; 100 keeps them fully bright"),
            min = 10,
            max = 100,
            step = 5,
            getFunc = function()
              return l.getSavedVars().backBarDimAlpha
            end,
            setFunc = function(value)
              l.getSavedVars().backBarDimAlpha = value
              backBar.updateStyle()
            end,
            width = "full",
            default = 50,
          },
          {
            type = "slider",
            name = text("Shift Bar Icon Desaturation"),
            tooltip = text("Desaturation of the shift bar icons; 0 keeps full color"),
            min = 0,
            max = 100,
            step = 5,
            getFunc = function()
              return l.getSavedVars().backBarDesaturation
            end,
            setFunc = function(value)
              l.getSavedVars().backBarDesaturation = value
              backBar.updateStyle()
            end,
            width = "full",
            default = 50,
          },
          {
            type = "slider",
            name = text("Shift Bar Scale"),
            tooltip = text("Scale of the shift bar relative to the main bar; applied on top of the action bar scale"),
            min = 40,
            max = 100,
            step = 5,
            getFunc = function()
              return l.getSavedVars().barShowShiftScalePercent
            end,
            setFunc = function(value)
              l.getSavedVars().barShowShiftScalePercent = value
              l.updateWidgets(views.updateWidgetShiftScalePercent)
              backBar.updateScale()
            end,
            width = "full",
            default = barSavedVarsDefaults.barShowShiftScalePercent,
            disabled = function()
              return not l.getSavedVars().barEnabled
            end,
          },
          {
            type = "description",
            text = "",
            title = text("Shift Bar Position"),
            width = "full",
            disabled = function()
              return not l.getSavedVars().barEnabled or not l.isShiftRowMovable()
            end,
          },
          {
            type = "button",
            name = text("Move Shift Bar"),
            tooltip = text("Show a draggable frame to position the shift bar"),
            func = function()
              SCENE_MANAGER:Hide("gameMenuInGame")
              l.openShiftBarFrame()
              zo_callLater(function()
                SetGameCameraUIMode(true)
              end, 10)
            end,
            width = "half",
            disabled = function()
              return not l.getSavedVars().barEnabled or not l.isShiftRowMovable()
            end,
          },
          {
            type = "button",
            name = text("Reset Shift Bar"),
            tooltip = text("Reset the shift bar position back to the default"),
            func = function()
              l.getSavedVars().barShiftOffsetX = barSavedVarsDefaults.barShiftOffsetX
              l.getSavedVars().barShiftOffsetY = barSavedVarsDefaults.barShiftOffsetY
              l.updateWidgets(views.updateWidgetShiftOffset)
              -- 动态预设下同步克隆行锚
              if backBar.refreshShiftRow then
                backBar.refreshShiftRow()
              end
              -- re-anchor the positioning frame if it is currently open
              if l.shiftBarFrame and not l.shiftBarFrame:IsControlHidden() then
                l.openShiftBarFrame()
              end
            end,
            width = "half",
            disabled = function()
              return not l.getSavedVars().barEnabled or not l.isShiftRowMovable()
            end,
          },
          {
            type = "slider",
            name = text("Label Offset (Shift Bar)"),
            tooltip = text("Adjust time label position on the shift bar"),
            min = -50,
            max = 50,
            step = 1,
            getFunc = function()
              return l.getSavedVars().barLabelYOffsetInShift
            end,
            setFunc = function(value)
              l.getSavedVars().barLabelYOffsetInShift = value
              l.updateWidgets(views.updateWidgetLabelYOffset)
            end,
            width = "full",
            disabled = function()
              return not l.getSavedVars().barEnabled
                or not l.getSavedVars().barLabelEnabled
                or l.getSavedVars().barPreset == "static"
            end,
            default = barSavedVarsDefaults.barLabelYOffsetInShift,
          },
          {
            type = "slider",
            name = text("Stack Label Offset (Shift Bar)"),
            min = -50,
            max = 50,
            step = 1,
            getFunc = function()
              return l.getSavedVars().barStackLabelYOffsetInShift
            end,
            setFunc = function(value)
              l.getSavedVars().barStackLabelYOffsetInShift = value
              l.updateWidgets(views.updateWidgetStackLabelYOffset)
            end,
            width = "full",
            disabled = function()
              return not l.getSavedVars().barEnabled
                or not l.getSavedVars().barStackLabelEnabled
                or l.getSavedVars().barPreset == "static"
            end,
            default = barSavedVarsDefaults.barStackLabelYOffsetInShift,
          },
        },
      },
      {
        type = "submenu",
        name = text("Time Labels"),
        controls = {
          {
            type = "checkbox",
            name = text("Show Time Labels"),
        tooltip = text("Display remaining time as text on timer bars"),
        getFunc = function()
          return l.getSavedVars().barLabelEnabled
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelEnabled = value
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelEnabled,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "dropdown",
        name = text("Label Font Name"),
        choices = {
          "MEDIUM_FONT",
          "BOLD_FONT",
          "CHAT_FONT",
          "ANTIQUE_FONT",
          "HANDWRITTEN_FONT",
          "STONE_TABLET_FONT",
          "GAMEPAD_MEDIUM_FONT",
          "GAMEPAD_BOLD_FONT",
        },
        getFunc = function()
          return l.getSavedVars().barLabelFontName
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelFontName = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelFontName,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
      },
      {
        type = "slider",
        name = text("Label Font Size"),
        min = 12,
        max = 48,
        step = 1,
        getFunc = function()
          return l.getSavedVars().barLabelFontSize
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelFontSize = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelFontSize,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
      },
      {
        type = "dropdown",
        name = text("Label Font Style"),
        choices = { "thick-outline", "soft-shadow-thick", "soft-shadow-thin", "outline" },
        getFunc = function()
          return l.getSavedVars().barLabelFontStyle
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelFontStyle = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelFontStyle,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
      },
      {
        type = "slider",
        name = text("Label Vertical Offset"),
        tooltip = text("Adjust time label position up or down"),
        min = -50,
        max = 50,
        step = 1,
        getFunc = function()
          return l.getSavedVars().barLabelYOffset
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelYOffset = value
          l.updateWidgets(views.updateWidgetLabelYOffset)
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelYOffset,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
      },
      {
        type = "checkbox",
        name = text("Hide Decimals When Long"),
        tooltip = text("Show only whole seconds when time remaining is above threshold"),
        getFunc = function()
          return l.getSavedVars().barLabelIgnoreDecimal
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelIgnoreDecimal = value
        end,
        width = "full",
        default = barSavedVarsDefaults.barLabelIgnoreDecimal,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
      },
      {
        type = "slider",
        name = text("Decimal Hide Threshold"),
        tooltip = text("Hide decimal portion when time remaining exceeds this value"),
        min = 0,
        max = 30,
        step = 0.5,
        getFunc = function()
          return l.getSavedVars().barLabelIgnoreDeciamlThreshold
        end,
        setFunc = function(value)
          l.getSavedVars().barLabelIgnoreDeciamlThreshold = value
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled
            or not l.getSavedVars().barLabelIgnoreDecimal
            or not l.getSavedVars().barLabelEnabled
        end,
        default = barSavedVarsDefaults.barLabelIgnoreDeciamlThreshold,
      },
      {
        type = "colorpicker",
        name = text("Low Priority Effect Color"),
        tooltip = text("Color for low priority effects (tail effects, Crux, etc.) displayed with angle brackets"),
        getFunc = function()
          return unpack(l.getSavedVars().barLowPriorityLabelColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barLowPriorityLabelColor = { r, g, b }
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
        default = {
          r = barSavedVarsDefaults.barLowPriorityLabelColor[1],
          g = barSavedVarsDefaults.barLowPriorityLabelColor[2],
          b = barSavedVarsDefaults.barLowPriorityLabelColor[3],
        },
      },
      {
        type = "colorpicker",
        name = text("Label Color"),
        getFunc = function()
          return unpack(l.getSavedVars().barLabelColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barLabelColor = { r, g, b }
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
        default = {
          r = barSavedVarsDefaults.barLabelColor[1],
          g = barSavedVarsDefaults.barLabelColor[2],
          b = barSavedVarsDefaults.barLabelColor[3],
        },
      },
      {
        type = "colorpicker",
        name = text("Label Ending Color"),
        tooltip = text("Label color when remaining time is below threshold"),
        getFunc = function()
          return unpack(l.getSavedVars().barLabelEndingColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barLabelEndingColor = { r, g, b }
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
        default = {
          r = barSavedVarsDefaults.barLabelEndingColor[1],
          g = barSavedVarsDefaults.barLabelEndingColor[2],
          b = barSavedVarsDefaults.barLabelEndingColor[3],
        },
      },
        },
      },
      {
        type = "submenu",
        name = text("Stack Labels"),
        controls = {
          {
            type = "checkbox",
            name = text("Show Stack Count"),
        tooltip = text("Display stack count for stackable effects"),
        getFunc = function()
          return l.getSavedVars().barStackLabelEnabled
        end,
        setFunc = function(value)
          l.getSavedVars().barStackLabelEnabled = value
        end,
        width = "full",
        default = barSavedVarsDefaults.barStackLabelEnabled,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "slider",
        name = text("Stack Label Vertical Offset"),
        tooltip = text("Adjust stack label position up or down"),
        min = -50,
        max = 50,
        step = 1,
        getFunc = function()
          return l.getSavedVars().barStackLabelYOffset
        end,
        setFunc = function(value)
          l.getSavedVars().barStackLabelYOffset = value
          l.updateWidgets(views.updateWidgetStackLabelYOffset)
        end,
        width = "full",
        default = barSavedVarsDefaults.barStackLabelYOffset,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barStackLabelEnabled
        end,
      },
      {
        type = "dropdown",
        name = text("Stack Label Font Name"),
        choices = {
          "MEDIUM_FONT",
          "BOLD_FONT",
          "CHAT_FONT",
          "ANTIQUE_FONT",
          "HANDWRITTEN_FONT",
          "STONE_TABLET_FONT",
          "GAMEPAD_MEDIUM_FONT",
          "GAMEPAD_BOLD_FONT",
        },
        getFunc = function()
          return l.getSavedVars().barStackLabelFontName
        end,
        setFunc = function(value)
          l.getSavedVars().barStackLabelFontName = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barStackLabelFontName,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barStackLabelEnabled
        end,
      },
      {
        type = "slider",
        name = text("Stack Label Font Size"),
        min = 12,
        max = 48,
        step = 1,
        getFunc = function()
          return l.getSavedVars().barStackLabelFontSize
        end,
        setFunc = function(value)
          l.getSavedVars().barStackLabelFontSize = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barStackLabelFontSize,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barStackLabelEnabled
        end,
      },
      {
        type = "dropdown",
        name = text("Stack Label Font Style"),
        choices = { "thick-outline", "soft-shadow-thick", "soft-shadow-thin", "outline" },
        getFunc = function()
          return l.getSavedVars().barStackLabelFontStyle
        end,
        setFunc = function(value)
          l.getSavedVars().barStackLabelFontStyle = value
          l.updateWidgets(views.updateWidgetFont)
        end,
        width = "full",
        default = barSavedVarsDefaults.barStackLabelFontStyle,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barStackLabelEnabled
        end,
      },
      {
        type = "colorpicker",
        name = text("Stack Label Color"),
        getFunc = function()
          return unpack(l.getSavedVars().barStackLabelColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barStackLabelColor = { r, g, b }
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barLabelEnabled
        end,
        default = {
          r = barSavedVarsDefaults.barStackLabelColor[1],
          g = barSavedVarsDefaults.barStackLabelColor[2],
          b = barSavedVarsDefaults.barStackLabelColor[3],
        },
      },
        },
      },
      {
        type = "submenu",
        name = text("Cooldown Line"),
        controls = {
          {
            type = "checkbox",
            name = text("Show Cooldown Line"),
        tooltip = text("Display a progress line under skill slots showing remaining cooldown"),
        getFunc = function()
          return l.getSavedVars().barCooldownVisible
        end,
        setFunc = function(value)
          l.getSavedVars().barCooldownVisible = value
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        default = barSavedVarsDefaults.barCooldownVisible,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "slider",
        name = text("Line Thickness"),
        min = 2,
        max = 8,
        step = 1,
        getFunc = function()
          return l.getSavedVars().barCooldownThickness
        end,
        setFunc = function(value)
          l.getSavedVars().barCooldownThickness = value
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barCooldownVisible
        end,
        width = "full",
        default = barSavedVarsDefaults.barCooldownThickness,
      },
      {
        type = "slider",
        name = text("Line Opacity"),
        min = 10,
        max = 100,
        step = 10,
        getFunc = function()
          return l.getSavedVars().barCooldownOpacity
        end,
        setFunc = function(value)
          l.getSavedVars().barCooldownOpacity = value
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barCooldownVisible
        end,
        width = "full",
        default = barSavedVarsDefaults.barCooldownOpacity,
      },
      {
        type = "colorpicker",
        name = text("Line Color"),
        getFunc = function()
          return unpack(l.getSavedVars().barCooldownColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barCooldownColor = { r, g, b }
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barCooldownVisible
        end,
        default = {
          r = barSavedVarsDefaults.barCooldownColor[1],
          g = barSavedVarsDefaults.barCooldownColor[2],
          b = barSavedVarsDefaults.barCooldownColor[3],
        },
      },
      {
        type = "slider",
        name = text("Line Ending Threshold"),
        tooltip = text("Change to ending color when remaining time is below this value"),
        min = 0,
        max = 4,
        step = 0.5,
        getFunc = function()
          return l.getSavedVars().barCooldownEndingSeconds
        end,
        setFunc = function(value)
          l.getSavedVars().barCooldownEndingSeconds = value
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barCooldownVisible
        end,
        width = "full",
        default = barSavedVarsDefaults.barCooldownEndingSeconds,
      },
      {
        type = "colorpicker",
        name = text("Line Ending Color"),
        tooltip = text("Line color when remaining time is below threshold"),
        getFunc = function()
          return unpack(l.getSavedVars().barCooldownEndingColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barCooldownEndingColor = { r, g, b }
          l.updateWidgets(views.updateWidgetCooldown)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barCooldownVisible
        end,
        default = {
          r = barSavedVarsDefaults.barCooldownEndingColor[1],
          g = barSavedVarsDefaults.barCooldownEndingColor[2],
          b = barSavedVarsDefaults.barCooldownEndingColor[3],
        },
      },
        },
      },
      {
        type = "submenu",
        name = text("Progress Bar"),
        controls = {
          {
            type = "checkbox",
            name = text("Show Progress Bar"),
        tooltip = text("Display a horizontal progress bar that shrinks from right to left"),
        getFunc = function()
          return l.getSavedVars().barProgressVisible
        end,
        setFunc = function(value)
          l.getSavedVars().barProgressVisible = value
          l.updateWidgets(views.updateWidgetProgress)
        end,
        width = "full",
        default = barSavedVarsDefaults.barProgressVisible,
        disabled = function()
          return not l.getSavedVars().barEnabled
        end,
      },
      {
        type = "colorpicker",
        name = text("Progress Bar Color"),
        getFunc = function()
          return unpack(l.getSavedVars().barProgressColor)
        end,
        setFunc = function(r, g, b, a)
          l.getSavedVars().barProgressColor = { r, g, b }
          l.updateWidgets(views.updateWidgetProgress)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barProgressVisible
        end,
        default = {
          r = barSavedVarsDefaults.barProgressColor[1],
          g = barSavedVarsDefaults.barProgressColor[2],
          b = barSavedVarsDefaults.barProgressColor[3],
        },
      },
      {
        type = "slider",
        name = text("Progress Bar Opacity"),
        tooltip = text("Transparency of the progress bar (0 = invisible, 100 = opaque)"),
        min = 10,
        max = 100,
        step = 5,
        getFunc = function()
          return l.getSavedVars().barProgressOpacity
        end,
        setFunc = function(value)
          l.getSavedVars().barProgressOpacity = value
          l.updateWidgets(views.updateWidgetProgress)
        end,
        width = "full",
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barProgressVisible
        end,
        default = barSavedVarsDefaults.barProgressOpacity,
      },
      {
        type = "dropdown",
        name = text("Progress Bar Direction"),
        tooltip = text("Horizontal: left-fixed, shrinks right to left. Vertical: bottom-fixed, shrinks top to bottom."),
        choices = { text("horizontal"), text("vertical") },
        choicesValues = { "horizontal", "vertical" },
        getFunc = function()
          return l.getSavedVars().barProgressDirection
        end,
        setFunc = function(value)
          l.getSavedVars().barProgressDirection = value
          l.updateWidgets(views.updateWidgetProgress)
        end,
        width = "full",
        default = barSavedVarsDefaults.barProgressDirection,
        disabled = function()
          return not l.getSavedVars().barEnabled or not l.getSavedVars().barProgressVisible
        end,
      },
        },
      },
    },
  }
  -- Action Bar 子菜单(整条缩放/位置/拖拽衬底，Layout 模块提供)：放在三个平铺控件之后、
  -- 其他子菜单之前，避免单个 checkbox 夹在子菜单之间
  -- 顺序：三个平铺控件 → 只保留一个大招(紧跟预设) → Action Bar 子菜单 → 其余子菜单
  local singleUltOption = {
    type = "checkbox",
    name = text("Keep Only One Ultimate Button"),
    tooltip = text("Show a single ultimate button (the native one, at its native position) that follows the active weapon bar; the second bar's ultimate button is hidden"),
    getFunc = function()
      return l.getSavedVars().barSingleUlt
    end,
    setFunc = function(value)
      l.getSavedVars().barSingleUlt = value
      if backBar.fullRelayout then
        backBar.fullRelayout()
      end
      -- 原生 8 号槽的比例/锚由 Layout 按这个开关决定(取消勾选时复原)
      layout.apply()
    end,
    width = "full",
    default = false,
    disabled = function()
      local preset = l.getSavedVars().barPreset
      return not l.getSavedVars().barEnabled or preset == "mini" or preset == "mainonly"
    end,
  }
  -- 顺序：预设 → 只保留一个大招 → 大招比例(键盘/手柄) → 其余单独选项(Track Quickslot 等)
  -- → Action Bar 子菜单 → 其余子菜单。子菜单位置按名字定位，不手数下标
  table.insert(barMenu.controls, 3, singleUltOption)
  table.insert(barMenu.controls, 4, layout.ultScaleOption("keyboard"))
  table.insert(barMenu.controls, 5, layout.ultScaleOption("gamepad"))
  local trackQuickslotIndex
  for i, option in ipairs(barMenu.controls) do
    if option.name == text("Track Quickslot Item") then
      trackQuickslotIndex = i
    end
  end
  table.insert(barMenu.controls, (trackQuickslotIndex or 6) + 1, layout.submenuOption())
  settings.addMenuOptions(barMenu)
end)
