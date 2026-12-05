-- esoui Lua-side constants (defined in esoui source, not in the engine API dump).
-- Engine constants that may already exist in the defs are guarded with `or`.
local function def(name, value) if _G[name] == nil then _G[name] = value end end
def("ACTION_BUTTON_TYPE_VISIBLE", 1)
def("ACTION_BUTTON_TYPE_HIDDEN", 0)
def("ACTION_BUTTON_TYPE_CONDITIONAL", 2)
def("ABILITY_SLOT_TYPE_ACTIONBAR", 0)
def("ACTION_BAR_FIRST_NORMAL_SLOT_INDEX", 2)
def("ACTION_BAR_ULTIMATE_SLOT_INDEX", 7)
def("ACTION_BAR_SLOTS_PER_PAGE", 6)
def("ACTIVE_WEAPON_PAIR_NONE", 0)
def("ACTIVE_WEAPON_PAIR_MAIN", 1)
def("ACTIVE_WEAPON_PAIR_BACKUP", 2)
def("ZO_GAMEPAD_ACTION_BUTTON_SIZE", 61)
def("ZO_GAMEPAD_ULTIMATE_BUTTON_SIZE", 67)
def("ACTION_BUTTON_BORDERS", { normal = "/esoui/art/actionbar/abilityframe64_up.dds",
  mouseDown = "/esoui/art/actionbar/abilityframe64_down.dds" })
def("ACTION_BUTTON_TIMER_TEXT_OFFSET_Y_DEFAULT_KEYBOARD", 0)
def("ACTION_BUTTON_TIMER_TEXT_OFFSET_Y_DEFAULT_GAMEPAD", 0)
def("TEXT_ALIGN_LEFT", 0) def("TEXT_ALIGN_CENTER", 1) def("TEXT_ALIGN_RIGHT", 2)
def("TEXT_ALIGN_TOP", 0) def("TEXT_ALIGN_BOTTOM", 2)
def("ANCHOR_CONSTRAINS_X", 1) def("ANCHOR_CONSTRAINS_Y", 2)
def("DL_BACKGROUND", 0) def("DL_TEXTURE", 1) def("DL_CONTROLS", 2) def("DL_OVERLAY", 3)
def("CT_NONE", -1) def("CT_CONTROL", 0) def("CT_TEXTURE", 1) def("CT_BACKDROP", 2) def("CT_LABEL", 4)
def("CT_BUTTON", 7) def("CT_STATUSBAR", 9) def("CT_COOLDOWN", 12)
def("MOUSE_BUTTON_INDEX_LEFT", 1) def("MOUSE_BUTTON_INDEX_RIGHT", 2)
def("MOUSE_CURSOR_DO_NOT_CARE", 0) def("MOUSE_CURSOR_PAN", 11)
def("ANIMATION_NONE", 0) def("ANIMATION_SIZE", 1) def("ANIMATION_SCALE", 2) def("ANIMATION_ALPHA", 3)
def("ANIMATION_TRANSLATE", 4) def("ANIMATION_TEXTURE", 5)
-- the engine dump lists these without values; only distinctness from PRIMARY(0)/BACKUP(1) matters here
def("HOTBAR_CATEGORY_QUICKSLOT_WHEEL", 3) def("HOTBAR_CATEGORY_COMPANION", 6) def("HOTBAR_CATEGORY_EMOTE_WHEEL", 4)
def("HOTBAR_CATEGORY_ALLY_WHEEL", 5) def("HOTBAR_CATEGORY_CHAMPION", 8) def("HOTBAR_CATEGORY_MEMENTO_WHEEL", 9)
def("HOTBAR_CATEGORY_DAEDRIC_ARTIFACT", 10) def("HOTBAR_CATEGORY_WEREWOLF", 11) def("HOTBAR_CATEGORY_TEMPORARY", 12)
def("HOTBAR_CATEGORY_TOOL_WHEEL", 13)
-- sound / color enum tables: any key resolves to itself
SOUNDS = setmetatable({}, { __index = function(_, k) return k end })
def("EVENT_ACTIVE_COMPANION_STATE_CHANGED", 131001) def("EVENT_SCREEN_RESIZED", 131002) def("EVENT_GAMEPAD_PREFERRED_MODE_CHANGED", 131003) def("EVENT_LAM_REFRESH", 131004)
def("ESO_Dialogs", {})
for _, n in ipairs({ "ZO_EaseOutQuadratic", "ZO_EaseInQuadratic", "ZO_EaseInOutQuadratic", "ZO_EaseOutCubic",
  "ZO_EaseInCubic", "ZO_EaseInOutCubic", "ZO_EaseZero", "ZO_EaseLinear", "ZO_EaseOutBack", "ZO_EaseInBack" }) do
  def(n, function(p) return p end)
end
def("UI_SETTING_SHOW_ACTION_BAR_BACK_ROW", 18) def("UI_SETTING_SHOW_ACTION_BAR_TIMERS", 19)
def("COMBAT_MECHANIC_FLAGS_ULTIMATE", 8) def("COMBAT_MECHANIC_FLAGS_WEREWOLF", 16)
def("ACTION_TYPE_CRAFTED_ABILITY", 10) def("ACTION_TYPE_NOTHING", 0) def("ACTION_TYPE_ITEM", 2) def("ACTION_TYPE_ABILITY", 1)
