-- Mock of esoui's ActionButton + the native action bar tree, faithful where ADR depends on it:
--  * HandleSlotChanged -> SetEnabled(true) re-shows a hidden slot (measured in game)
--  * ApplyStyle applies the template (dims; ult templates re-show their decorations) and
--    calls ApplySwapAnimationStyle (the class method Layout replaces)
--  * native ApplyStyle anchors per actionbar.lua KEYBOARD/GAMEPAD_CONSTANTS
local C = require("mock.control")
local E = require("mock.engine")
local M = {}

local TEMPLATES = {
  ZO_ActionButton = { 50, 47 }, ZO_ActionButton_Keyboard_Template = { 50, 47 },
  ZO_ActionButton_Gamepad_Template = { 64, 61 },
  ZO_UltimateActionButton = { 50, 47 }, ZO_UltimateActionButton_Keyboard_Template = { 50, 47 },
  ZO_UltimateActionButton_Gamepad_Template = { 70, 67 },
}
local ULT_DECOR = { "UltimateBar", "LeadingEdge", "FillAnimationLeft", "FillAnimationRight", "Decoration",
  "Frame", "LeftKeybind", "RightKeybind" }

function ZO_GetPlatformTemplate(name)
  return name .. "_" .. (E.state.gamepad and "Gamepad" or "Keyboard") .. "_Template"
end

function ApplyTemplateToControl(control, template)
  control.template = template
  local dims = TEMPLATES[template]
  if dims then
    control:SetDimensions(dims[1], dims[1])
    local fc = control:GetNamedChild("FlipCard")
    if fc then fc:SetDimensions(dims[2], dims[2]) end
  end
  if template:find("UltimateActionButton", 1, true) then
    for _, name in ipairs(ULT_DECOR) do
      local c = control:GetNamedChild(name)
      if c then c:SetHidden(false) end
    end
  end
end

local AB = {}
AB.__index = AB
M.ActionButton = AB
ActionButton = AB

local ABILITY_CHILDREN = { "Button", "FlipCard", "Icon", "CooldownIcon", "BG", "Status", "ActivationHighlight",
  "Glow", "Cooldown", "CooldownCompleteAnimation", "CooldownEdge", "ButtonText", "StackCountText", "TimerText",
  "TimerOverlay", "CountText", "DropCallout", "Backdrop" }

function AB:New(slotNum, buttonType, parent, template, hotbar)
  local controlName
  if hotbar == HOTBAR_CATEGORY_COMPANION then
    controlName = "CompanionUltimateButton"
  elseif hotbar == HOTBAR_CATEGORY_QUICKSLOT_WHEEL then
    controlName = "QuickslotButton"
  else
    controlName = "ActionButton" .. slotNum
  end
  local slot = C.WINDOW_MANAGER:CreateControlFromVirtual(controlName, parent, template)
  local names = {}
  for i, n in ipairs(ABILITY_CHILDREN) do names[#names + 1] = n end
  if template:find("Ultimate", 1, true) then
    for _, n in ipairs(ULT_DECOR) do names[#names + 1] = n end
    names[#names + 1] = "ReadyBurst"
    names[#names + 1] = "ReadyLoop"
  end
  local self = setmetatable({ slot = slot, buttonType = buttonType, hasAction = false, inCooldown = false,
    showingCooldown = false, noUpdates = false, hotbarSwapAnimation = nil }, AB)
  slot.slotNum = slotNum
  slot.hotbarCategory = hotbar
  for _, n in ipairs(names) do
    local ctype = (n == "Button") and CT_BUTTON or (n == "ButtonText" or n == "StackCountText" or n == "TimerText"
      or n == "CountText") and CT_LABEL or (n == "Backdrop" or n == "Frame") and CT_BACKDROP
      or (n == "Cooldown") and CT_COOLDOWN or CT_TEXTURE
    C.WINDOW_MANAGER:CreateControl(controlName .. n, slot, ctype)
  end
  ApplyTemplateToControl(slot, template)
  local fc = slot:GetNamedChild("FlipCard")
  fc:SetAnchor(CENTER, nil, CENTER, 0, 0)
  local icon = slot:GetNamedChild("Icon")
  icon:SetAnchorFill(fc)
  slot:GetNamedChild("Button"):SetAnchorFill(slot)
  self.button = slot:GetNamedChild("Button")
  self.flipCard = fc
  self.bg = slot:GetNamedChild("BG")
  self.icon = icon
  self.glow = slot:GetNamedChild("Glow")
  self.buttonText = slot:GetNamedChild("ButtonText")
  self.countText = slot:GetNamedChild("CountText")
  self.stackCountText = slot:GetNamedChild("StackCountText")
  self.timerText = slot:GetNamedChild("TimerText")
  self.timerOverlay = slot:GetNamedChild("TimerOverlay")
  self.cooldown = slot:GetNamedChild("Cooldown")
  self.cooldownCompleteAnim = slot:GetNamedChild("CooldownCompleteAnimation")
  self.cooldownIcon = slot:GetNamedChild("CooldownIcon")
  self.cooldownEdge = slot:GetNamedChild("CooldownEdge")
  self.status = slot:GetNamedChild("Status")
  self.decoration = slot:GetNamedChild("Decoration")
  self.button.slotNum = slotNum
  self.button.slotType = ABILITY_SLOT_TYPE_ACTIONBAR
  self.button.hotbarCategory = hotbar
  self.button.actionId = nil
  return self
end

function AB:GetSlot() return self.slot.slotNum end
function AB:GetHotbarCategory() return self.slot.hotbarCategory end
function AB:GetButtonType() return self.buttonType end
function AB:HasAction() return self.hasAction end
function AB:SetShowBindingText(visible) if self.buttonText then self.buttonText:SetHidden(not visible) end end
function AB:OnPress() end
function AB:OnRelease() end
function AB:ResetVisualState() end
function AB:SetEnabled(enabled) self.slot:SetEnabled(enabled) end
function AB:HandleSlotChanged(hotbar)
  self.slot.hotbarCategory = hotbar
  self.hasAction = true
  if self.icon then self.icon:SetTexture("/esoui/art/icons/ability_" .. self.slot.slotNum .. ".dds") end
  self:SetEnabled(true)
end
function AB:Clear() self.hasAction = false end
function AB:UpdateState() end
function AB:UpdateUsable() end
function AB:UpdateCooldown() end
function AB:UpdateActivationHighlight() end
function AB:SetTimer() end
function AB:SetStackCount() end
function AB:SetFillBar() end
function AB:SetCooldownEdgeState() end
function AB:RefreshCooldown() end
function AB:ShowKeys() end
function AB:HideKeys() end
function AB:AnchorKeysOut() end
function AB:SlideKeysIn() end
function AB:SlideKeysOut() end
function AB:UpdateUltimateMeter() end
function AB:UpdateCurrentUltimateMax() end
function AB:SetUltimateMeter() end
function AB:RefreshUltimateNumberVisibility() end
function AB:PlayUltimateReadyAnimations() end
function AB:StopUltimateReadyAnimations() end
function AB:PlayGlow() end
function AB:SetNeedsAnimationParameterUpdate() end
function AB:ResetBounceAnimation() end
function AB:PlayAbilityUsedBounce() end
function AB:SetupBounceAnimation()
  self.bounceAnimation = ANIMATION_MANAGER:CreateTimelineFromVirtual("ActionSlotBounceAnimation", self.flipCard)
end
function AB:SetupKeySlideAnimation()
  self.keySlideAnimation = ANIMATION_MANAGER:CreateTimelineFromVirtual("UltimateAbilityButtonSlideLeft", self.slot)
end
function AB:SetupTimerSwapAnimation()
  self.timerSwapAnimation = ANIMATION_MANAGER:CreateTimelineFromVirtual("TimerSwapAnimation", self.slot)
end
function AB:SetupSwapAnimation(onHalf, onDone)
  local tl = ANIMATION_MANAGER:CreateTimelineFromVirtual("HotbarSwapAnimation", self.flipCard)
  tl:GetFirstAnimation():SetHandler("OnStop", function(anim) onHalf(anim, self) end)
  tl:GetLastAnimation():SetHandler("OnStop", function(anim) onDone(anim, self) end)
  self.hotbarSwapAnimation = tl
end
function AB:ApplyAnchor(target, offsetX, isAnchoredLeft)
  if not isAnchoredLeft then
    self.slot:SetAnchor(LEFT, target, RIGHT, offsetX, 0)
  else
    self.slot:SetAnchor(RIGHT, target, LEFT, -offsetX, 0)
  end
end
-- native version (Layout replaces the class method with a scale-normalized one)
function AB:ApplySwapAnimationStyle()
  local timeline = self.hotbarSwapAnimation
  if timeline then
    local width, height = self.flipCard:GetDimensions()
    local first = timeline:GetFirstAnimation()
    local last = timeline:GetLastAnimation()
    first:SetStartAndEndWidth(width, width)
    first:SetStartAndEndHeight(height, 0)
    last:SetStartAndEndWidth(width, width)
    last:SetStartAndEndHeight(0, height)
  end
end
function AB:ApplyStyle(template)
  ApplyTemplateToControl(self.slot, template)
  self:ApplySwapAnimationStyle()
  if self.decoration then self.decoration:SetHidden(E.state.gamepad) end
end

-- native bar -------------------------------------------------------------------
M.buttons = {}
M.backBarSlots = {}
M.quickslotButton = nil
M.companionUltimateButton = nil

function ZO_ActionBar_GetButton(slotNum, hotbarCategory)
  hotbarCategory = hotbarCategory or E.state.activeHotbar
  if hotbarCategory == HOTBAR_CATEGORY_COMPANION then
    if slotNum == ACTION_BAR_ULTIMATE_SLOT_INDEX + 1 then return M.companionUltimateButton end
  elseif hotbarCategory == HOTBAR_CATEGORY_QUICKSLOT_WHEEL then
    return M.quickslotButton
  end
  return M.buttons[slotNum]
end

function ZO_WeaponSwap_SetPermanentlyHidden(ctrl, hidden)
  ctrl.permanentlyHidden = hidden
  ctrl:SetHidden(hidden or (ctrl.unearned or false))
end

local KEYBOARD = { abilitySlotOffsetX = 2, ultimateSlotOffsetX = 62, quickslotOffsetXFromCompanionUltimate = 18,
  quickslotOffsetXFromFirstSlot = 5, anchorY = 0, width = 483, weaponSwapOffsetX = 59, weaponSwapOffsetY = -4,
  showKeybindBG = true, showWeaponSwapButton = true }
local GAMEPAD = { abilitySlotOffsetX = 10, ultimateSlotOffsetX = 65, quickslotOffsetXFromCompanionUltimate = 45,
  quickslotOffsetXFromFirstSlot = 5, anchorY = -25, width = 606, weaponSwapOffsetX = 61, weaponSwapOffsetY = 4,
  showKeybindBG = false, showWeaponSwapButton = false }

local function style()
  return E.state.gamepad and GAMEPAD or KEYBOARD
end
M.style = style

local function setCompanionAnchors()
  local s = style()
  local companion = DoesUnitExist("companion") and HasActiveCompanion()
  if companion then
    M.keybindBG:SetDimensions(580, 64)
    M.keybindBG:SetAnchor(BOTTOM, nil, BOTTOM, -34, 0)
    local xOffset = s.quickslotOffsetXFromCompanionUltimate
    M.quickslotButton:ApplyAnchor(M.companionUltimateButton.slot, xOffset, true)
  else
    M.keybindBG:SetDimensions(512, 64)
    M.keybindBG:SetAnchor(BOTTOM, nil, BOTTOM, 0, 0)
    M.quickslotButton:ApplyAnchor(M.weaponSwapCtrl, s.quickslotOffsetXFromFirstSlot, true)
  end
end

-- mirrors actionbar.lua ApplyStyle
function M.nativeApplyStyle()
  local s = style()
  local bar = M.bar
  bar:ClearAnchors()
  bar:SetAnchor(BOTTOM, C.GuiRoot, BOTTOM, 0, s.anchorY)
  bar:SetWidth(s.width)
  local lastButton
  for slot = 3, 8 do
    local button = M.buttons[slot]
    local template = slot == 8 and ZO_GetPlatformTemplate("ZO_UltimateActionButton")
      or ZO_GetPlatformTemplate("ZO_ActionButton")
    button:ApplyStyle(template)
    if slot < 8 then
      local target = lastButton and lastButton.slot
      if not lastButton then
        M.weaponSwapCtrl:ClearAnchors()
        M.weaponSwapCtrl:SetAnchor(TOPLEFT, nil, TOPLEFT, s.weaponSwapOffsetX, s.weaponSwapOffsetY)
        target = M.weaponSwapCtrl
      end
      button:ApplyAnchor(target, s.abilitySlotOffsetX)
      lastButton = button
    else
      button:ApplyAnchor(M.buttons[7].slot, s.ultimateSlotOffsetX)
      M.companionUltimateButton:ApplyStyle(ZO_GetPlatformTemplate("ZO_UltimateActionButton"))
      M.companionUltimateButton:ApplyAnchor(M.buttons[3].slot, s.ultimateSlotOffsetX, true)
      setCompanionAnchors()
    end
  end
  M.quickslotButton:ApplyStyle(ZO_GetPlatformTemplate("ZO_ActionButton"))
  M.keybindBG:SetHidden(not s.showKeybindBG)
  ZO_WeaponSwap_SetPermanentlyHidden(M.weaponSwapCtrl, not s.showWeaponSwapButton)
end

function M.build()
  local root = C.GuiRoot
  local bar = C.WINDOW_MANAGER:CreateTopLevelWindow("ZO_ActionBar1")
  bar:SetDimensions(483, 70)
  M.bar = bar
  ZO_ActionBar1 = bar
  local bg = C.WINDOW_MANAGER:CreateControl("ZO_ActionBar1KeybindBG", bar, CT_TEXTURE)
  bg:SetDimensions(512, 64)
  M.keybindBG = bg
  local ws = C.WINDOW_MANAGER:CreateControl("ZO_ActionBar1WeaponSwap", bar, CT_BUTTON)
  ws:SetDimensions(52, 58)
  ws.activeWeaponPair, ws.disabled, ws.unearned = ACTIVE_WEAPON_PAIR_MAIN, false, false
  ws.permanentlyHidden = false
  C.WINDOW_MANAGER:CreateControl("ZO_ActionBar1WeaponSwapLock", ws, CT_TEXTURE):SetDimensions(26, 26)
  ws.lockIcon = ws:GetNamedChild("Lock")
  ws:SetText("1")
  M.weaponSwapCtrl = ws
  for slot = 3, 8 do
    local template = slot == 8 and "ZO_UltimateActionButton" or "ZO_ActionButton"
    local b = AB:New(slot, ACTION_BUTTON_TYPE_VISIBLE, bar, template, HOTBAR_CATEGORY_PRIMARY)
    if slot < 8 then b:SetupSwapAnimation(function() end, function() end) end
    b:SetupBounceAnimation()
    b:SetupTimerSwapAnimation()
    if slot == 8 then b:SetupKeySlideAnimation() end
    M.buttons[slot] = b
  end
  M.quickslotButton = AB:New(1, ACTION_BUTTON_TYPE_VISIBLE, bar, "ZO_ActionButton", HOTBAR_CATEGORY_QUICKSLOT_WHEEL)
  M.quickslotButton:SetupBounceAnimation()
  M.companionUltimateButton = AB:New(8, ACTION_BUTTON_TYPE_VISIBLE, bar, "ZO_UltimateActionButton",
    HOTBAR_CATEGORY_COMPANION)
  M.companionUltimateButton:SetupBounceAnimation()
  M.companionUltimateButton:SetupKeySlideAnimation()
  M.companionUltimateButton:SetupTimerSwapAnimation()
  M.nativeApplyStyle()
end

-- weapon swap as the engine does it: flip timelines play; half-done callback re-syncs content
function M.weaponSwap()
  E.state.weaponPair = E.state.weaponPair == ACTIVE_WEAPON_PAIR_MAIN and ACTIVE_WEAPON_PAIR_BACKUP
    or ACTIVE_WEAPON_PAIR_MAIN
  E.state.activeHotbar = E.state.activeHotbar == HOTBAR_CATEGORY_PRIMARY and HOTBAR_CATEGORY_BACKUP
    or HOTBAR_CATEGORY_PRIMARY
  for slot = 3, 8 do
    local b = M.buttons[slot]
    if b.hotbarSwapAnimation and slot < 8 then
      b.noUpdates = true
      b.hotbarSwapAnimation:PlayFromStart()
    end
  end
  E.fire(EVENT_ACTIVE_WEAPON_PAIR_CHANGED, E.state.weaponPair, false)
  E.fire(EVENT_ACTION_SLOTS_ACTIVE_HOTBAR_UPDATED, true)
end

return M
