# AGENTS.md

This file provides guidance to AI coding agents when working with code in this
repository.

## Project Overview

Action Duration Reminder is an Elder Scrolls Online (ESO) addon that tracks
ability cooldowns, buff durations, and DoT timers. It displays countdown timers
on the action bar and can show popup alerts when effects expire.

## Build Commands

There is no Gradle wrapper in the repo; use the system `gradle` command.

```bash
# Build distribution zip
gradle distZip

# Build the embedded/ distribution (guarded, UI-less core sources)
gradle buildEmbedded

# Install to ESO Live directory (requires gradle.properties)
gradle installToLive

# Install to ESO PTS directory (requires gradle.properties)
gradle installToPTS

# Upload to esoui.com (requires API token in gradle.properties)
gradle upload
```

The `gradle.properties` file must define (may live at user level,
`~/.gradle/gradle.properties`, as on this machine):

- `ESO_LIVE_ADDONS_DIR` - path to ESO live addons folder
- `ESO_PTS_ADDONS_DIR` - path to ESO PTS addons folder
- `com.esoui.apiToken` - API token for esoui.com uploads

Build tool notes:

- Cold daemon start on Windows takes 30-60s legitimately (JVM + antivirus
  scan); `gradle --status` shows an idle daemon.
- Client disconnect does not stop the daemon - after an abort, a re-run
  reporting `UP-TO-DATE` proves the previous run completed.
- `test/ADRHostTest/libs/` is gitignored; refresh it with
  `cp -r build/embedded test/ADRHostTest/libs/ADR` after `buildEmbedded`.
- Type check = headless LuaLS (reads `.luarc.json`: ESO API defs + esoui
  source). Run after every edit batch, before handing over; the baseline is 0
  problems - keep it there. `luac -p` is not a substitute (it cannot see a
  non-existent API name):
  `"$HOME/AppData/Local/nvim-data/mason/packages/lua-language-server/bin/lua-language-server.exe" --check=. --configpath=.luarc.json --checklevel=Warning --logpath=build/lslog --metapath=build/lsmeta > build/lscheck.txt 2>&1`
  (~20s warm; strip ANSI with `sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g'`).
- Headless UI simulator: `lua test/UISim/run.lua [scenario]` - loads the real
  sources against a mock ESO UI/engine (test/UISim/README.md) and runs event
  sequences (ticks, weapon swaps, platform switches, menu changes). Run it after
  every BackBar/Layout/Bar/Views change. Every state-logic fix (who hides, shows,
  anchors or scales a control) ships with a scenario that fails on the previous
  revision (`ADR_SIM_SRC=<old dir> lua test/UISim/run.lua`) and passes on the fix.
  In-game verification is reserved for visuals (animation, textures, geometry
  feel) - stop round-tripping state bugs through the maintainer. Known simulator
  limits: no draw order, no textures, no engine-side mixed-size residue after a
  platform switch.

Version numbers are extracted from the first line of `changelog`.

## Architecture

### Module System

The addon uses a consistent module pattern. Each module file follows this
structure:

```lua
local addon = ActionDurationReminder
local l = {}  -- private table
local m = {l=l}  -- public table
-- ... implementation ...
addon.register("ModuleName#M", m)
```

### Extension Points

Modules communicate through an extension system:

```lua
-- Define extension key
m.EXTKEY_UPDATE = "Core:update"

-- Register extension handler
addon.extend(settings.EXTKEY_ADD_DEFAULTS, function()
  settings.addDefaults(defaults)
end)

-- Call extensions
addon.callExtension(m.EXTKEY_UPDATE)
```

### Key Extension Keys

- `Settings:addDefaults` - Add default saved variable values
- `Settings:addMenus` - Add settings menu options
- `Core:update` - Called every frame update (100ms interval)

### Load Order (from ActionDurationReminder.txt - the manifest is the truth)

`Addon.lua` (framework) -> `Utils.lua` -> `i18n/*.lua` -> `Settings.lua` ->
`UpgradeNotice.lua` -> `Models.lua` (Ability/Action/Effect) -> `Core.lua`
(combat events, action/effect matching) -> `Layout.lua` (bar scale/position,
measurement helper) -> `Views.lua` (widgets, cooldown UI) -> `MiniBar.lua` ->
`BackBar.lua` (clone rows) -> `Bar.lua` (timers on slots, menu) -> `Alert.lua`
-> `ChatAlert.lua` -> `Patch.lua` (attribute-bar auto-move) -> `Debug.lua` ->
`DebugWindow.lua`.

Modules resolve dependencies with `addon.load("X#M")` at FILE LOAD time, so a
provider must be registered above every consumer (Layout sits before Views
for exactly this reason).

### Data Models

- **Ability** - Skill info (id, name, icon, description)
- **Action** - A performed skill with timing (startTime, duration, endTime,
  effectList, stackCount)
- **Effect** - A buff/debuff instance (ability, unitTag, startTime, endTime,
  stackCount)

### Saved Variables

Stored in `ADRSV` with account-wide option. Each module adds its defaults via
the extension system.

## Debugging

Debug logging is controlled via the Settings menu under Debug section:

- Enable "Debug Logging" master switch
- Use "Ability Name Filter" to filter by ability name (Lua pattern)
- Enable/disable individual debug sub-switches

Debug switches and sub-switches are defined in Core.lua and Models.lua:

- `DS_ACTION` - Action debug (find, new, match, unref, stack, remove, delete,
  save, clear)
- `DS_EFFECT` - Effect debug (gain, fade, update, refresh, transfer, miss,
  match)
- `DS_COMBAT` - Combat debug (event, fade, stack, tick, duration, channel)
- `DS_FILTER` - Filter debug (accept, reject)
- `DS_TARGET` - Target debug (track)
- `DS_MODEL` - Model debug (stack, purge)

Log format: `[XX*]` where XX is the debug marker (e.g., `[AFA]` = Action Find
Action found)

## Key Files

- `Core.lua` `l.onUpdate` (fires the `Core:update` extension every 100ms),
  `l.onCombatEvent`, `l.onEffectChanged` - event handling
- `Models.lua` `m.newAction`, `m.newEffect`, `mAbility.matches`,
  `mAction.getEndTime`, `mAction.saveEffect` - data structures and matching
- `Bar.lua` `l.onCoreUpdate`, `l.updateWidgets` - timer bar update
- `Alert.lua` `l.showAlert`, `l.openAlertFrame` - popup display

(Function names, not line numbers: these files are 1300-2500 lines and line
numbers drift every release.)

## Localization

Language files in `i18n/` use `put(key, translation)` pattern. Files are named
by language code (en, zh, de, fr, es, ja, pt, ru). The manifest loads
`$(language).lua` dynamically based on client language.

## ESO UI Interop Lessons (BackBar & beyond)

Hard-won during v3.170-v3.173 double-bar development. Read before touching anything
that overrides or fights the native action bar UI.

### Error handling: no defensive pcall (3.176)

All 18 `pcall()` wrappers around native UI calls were removed in 3.176 and the
repo is at zero - keep it there. A known failure condition becomes an
explicit guard or a once-per-session attempt whose error surfaces once;
the designed fallbacks (clone row -> texture row, static -> dynamic) live in
the code path, not in a swallowed error. A pcall hides the real error, the
line, and the stack - the three things a debugging session needs.
New code: no `pcall`/`xpcall` anywhere. Known preconditions become explicit
`if` guards; unknown ones stay unguarded so a throw marks the investigation
start; a designed fallback uses an attempt-once latch (`createAttempted`,
`staticRowsAttempted`, `l.creating`) - error surfaces once, then stand down.

### Evidence discipline before anything public (changelog, forum replies)

Four times in one session a plausible inference was written as fact into the
changelog or a moderator reply and had to be retracted (BUI blamed for a bug
that reproduced without it; "reproduces with only ADR" never tested; two
constants declared valid when `/script` showed nil; "labels word-wrap by
default" inferred from an enum). Rules:

- Tag every conclusion: MEASURED (in-game dump, `/script`, A/B) / DOCUMENTED
  (API txt, esoui source line) / INFERRED. Only the first two may enter a
  changelog, an esoui reply, or a user-facing statement. An inference may
  drive analysis, but must be labelled as one when spoken.
- "No counter-example found" is not "holds". A constant exists only if the
  API documentation or a `/script` probe says so; a nil passed to a setter
  not throwing proves nothing about the behavior.
- Third-party-conflict claims need an A/B with that addon removed (and the
  rest of the load order kept). Reading its source is a hypothesis, not a
  finding.
- The changelog is a public document: state symptom, cause, fix - only what
  was verified; no internals (draw triples, file names) unless they ARE the
  user-visible fact; released version sections are never edited afterwards.

### Release compliance (esoui.com rules t=10790 + t=11)

Checked per release, not per upload only:

- `## DependsOn` uses `>=` with the library's `## AddOnVersion` INTEGER (not
  its Version string); the non-optional dependency is also named at the TOP
  of the esoui description page (Minion shows it).
- No global leakage: every top-level symbol `local`; the only intended
  global is `_G[NAME] = m` in Addon.lua. Grep top-level assignments before
  release.
- SavedVariables: a structure/version change resets user data - ship a
  migration routine or do not change it.
- Credits for borrowed code OR IDEAS go into the esoui description (a code
  comment is not enough): FancyActionBar is credited for the clone-row
  approach. AI use is disclosed in the description too.
- Changelog goes to the esoui Changelog tab (gradle upload does this),
  newest first; description page stays description.
- Upload payload: zip only, no executables, no nested zips, no
  wowmatrix.dat; `compatible` accepts a comma-separated version list
  (`"12.1.0,12.2.0"`).
- The esoui addon check flags: unfiltered high-frequency events (use
  `AddFilterForEvent`, see the POWER_UPDATE fix in 3.176), globals missing
  from the API docs (verify each - they were real bugs, not doc gaps),
  outdated dependency minimums, defensive pcall (now zero).

### The state-ownership contract

Every place we override native UI state needs a written contract, or it WILL
break later (each of these caused real incident chains):

- WHAT we change (anchors, dims, visibility, template)
- WHEN the native system re-applies it (template replay comes via BOTH a Lua
  path (`ApplyTemplateToControl`, hookable) AND a C-internal path (invisible
  to Lua hooks); swap/platform/keybind chains re-apply at unpredictable times)
- WHEN we re-assert (same frame via PostHook, or heartbeat guard as backstop)
- WHEN we stand down (leaving a preset/platform must DISARM - see the
  `exitStatic` disarm of `nativeUltResized`, which was causing our own armed
  reapply hook to tamper the re-parented 1-5/T labels in static)

### Proven-stable patterns (prefer these over fighting)

0. **Zero-coupling feature modules**: self-contained - load only
   Settings/Core/Models, hold no references to the module they accompany,
   share only value tables such as `PRESET_VALUES` (MiniBar v3.172, Layout
   v3.177). Heartbeat polling is reserved for STUBBORN inputs that have no
   elegant control (native template replay, engine re-shows) - never for
   settings whose writers are enumerable: there the producer exposes an
   on-change callback (`Layout.onLayoutChange` -> BackBar re-lays out its
   rows) instead of a per-tick signature poll. If you are adding
   "notify the other module" hooks from menu callbacks, route them through
   the producer's callback, not through the menu.
1. **Re-parent** (`SetParent` out of the native subtree) rather than
   re-anchor: template replay finds controls by GLOBAL NAME and re-anchors
   them wherever they live. Keep a heartbeat guard (C paths can still reach
   it); store the reference, `GetNamedChild` will not find it
   (`pinnedKeybindTexts`, `pinnedQsLabel`, `pinnedUltLk/Rk`).
2. **Template selection over pixel transcription**:
   `ApplyStyle(ZO_GetPlatformTemplate("ZO_Y_Template"))` is platform-adaptive
   with zero literals; hand-coded pixels must each be reversed on every
   transition and historically left mixed keyboard/gamepad residue. A template
   resets everything it defines - audit consumers after the application site
   (`setNativeKeybindOffset` after `applyNativeAbilityStyle`).
3. **Platform-aware arming, and no unguarded one-shot latches**: mutation
   machinery (resize hooks, template re-application, `if adjusted then return
   end`) must early-return where it does not apply and DISARM when leaving
   that platform/preset - an armed hook in the wrong context is a time bomb.
   "Set once, stays" is false in ESO: re-assert after every known replay path,
   or use a full-match heartbeat guard (single anchor, correct relativeTo AND
   relativePoint - relativePoint tampering keeps the parent, so comparing
   relativeTo alone misses it).
4. **Single truth for value domains, fail-open for branches**: one
   code-level table per domain, referenced by every consumer
   (`PRESET_VALUES`, `currentSlotSize`) - a "register here" COMMENT is not a
   source of truth, and separate literals drift (v3.172: the validator reset
   the new `mini`/`mainonly` values on every load; four paths re-derived
   platform dims). Branches fail OPEN (unknown value -> safe default), never
   closed (validate-then-reset user data). Invisible "truths"
   (template-injected draw triples) are dumped (`GetDrawLayer/Tier/Level`),
   not guessed.

### ESO API facts (verified against esoui source, not guessed)

- **Draw order (v3.171-3.173)**: `layer → tier → level → tree order (depth-first + creation order)`. Layer/tier/level are GLOBAL comparators within the layer; tree order only breaks exact ties. Template chains inject triples (gamepad icon = 0/1/1, native border BD = 0/1/0; negative tiers clamp to 0). `SetDraw*` is per-control and does NOT inherit to children; an UNSET control is the default (0,0,0) and loses to any explicit tier/level - 'unset and hope' is not a placement strategy.
- **The sink trick** (a whole subtree below another sibling subtree): parent it under an EARLIER XML child (`ZO_ActionBar1WeaponSwap`; children order KeybindBG→WeaponSwap→slot buttons, KeybindBG hidden in gamepad) and make every control inside tie-or-below the native counterparts' triples (`setCloneSize` zeroes border-ish children, sinks icons to 0/1/0). Draggable rows only: the native back row (late children of ZO_ActionBar1) is designed to float ABOVE the bar, and sinking a fixed native-replica row buries it (invisible on gamepad's taller/tighter slots). Match interaction semantics, not the superficial "second row" look.
- **NEVER exact-tie overlay segments with their own icon** (v3.173 law): a segment at exactly the icon's triple wins by tree order while it is the ONLY segment alive; a SECOND segment flips the order and earlier segments drop UNDER their icons (seen on the clone row; self-heals when the front timer ends). Segments sit ONE LEVEL ABOVE their own bar's icon: since v3.175 the main-bar triple is computed at first-segment creation (max child triple of the slot + 1 level, cached per widget; native-only slots resolve to [0/1/2] over the icon [0/1/1]; third-party skins such as BUI's Edge [2/0/0] push it higher); clone segments are fixed [-/1/1] over the clone icon [-/1/0], which also ties with native icons [0/1/1] so the WeaponSwap-hosted row still sinks under the native bar on overlap.
- **Hidden parents hide the entire subtree.** `WeaponSwap` and `KeybindBG` are natively PERMANENTLY HIDDEN in gamepad - never parent a row container under them unless you also un-hide them (BackBar does, deliberately, in dynamic mode). `QuickslotButton`/`ZO_ActionBar1` itself are always-visible hosts.
- **Control names go into the GLOBAL name registry.** `CreateControl("Icon", ...)` collides on the second slot ("Duplicate name"). Anonymous children (`nil` name) + stored references; `GetNamedChild` no longer finds them (that's fine, you have the refs).
- **Virtual template names must be verified, never assumed.** `CreateControlFromVirtual(nil, parent, "ZO_StatusBar")` fails - no such virtual. The keyboard back-row fill bar is a BARE `CT_STATUSBAR` (no template inheritance in the XML; only the gamepad override inherits `ZO_GamepadStatusBarMedium`).
- **DDS art-layer semantics are black boxes.** Back-row art trio: `Frame` = decorative capsule border; `BG(BLANK)` = a FULL-COVER panel that erases everything beneath it (including the Frame border) - NOT a corner mask; `Overlay` = the desaturation veil AND the source of the native resting "border" feel. Three rounds of wrong inference (mask theory → cover theory → border-origin theory) were settled only by the user's eyes on the live native feature. Art questions are settled empirically or not at all.
- **Platform-switch hooks: use `ZO_PlatformStyle:New(callback)`** (the repo's proven mechanism - Bar/BackBar use it; fires once immediately at creation and again at the correct point in the native platform chain). A raw `EVENT_GAMEPAD_PREFERRED_MODE_CHANGED` + `zo_callLater` handler proved unreliable (garbled layout after switching back).
- **Every platform-dependent creation value must be re-applied by relayout.** The full list for a row: control dims, anchors, art FILES, **TextureCoords** (keyboard and gamepad arts occupy different atlas regions - stale coords corrupt the art while all geometry checks green), child anchors (fill bar, icons), scale. A broken-vs-healthy dump diff with IDENTICAL geometry points straight at render state (texture sampling, layers) that geometry dumps can't see.
- `ActionSlotHasActivationHighlight(slot, hotbar)` returns STALE values for
  the inactive hotbar (engine only maintains active-bar slot state; swap
  refreshes it). No public API gives live truth for inactive bars; FAB does
  not render clone highlights at all. We poll `UpdateActivationHighlight`
  and accept stale-until-swap (glow prompts usage; unused-glow stuck is the
  accepted rare case).
- `ApplySwapAnimationStyle` (native) reads the CURRENT FlipCard dims - scale-INCLUDED - to set the SIZE
  animation's start/end; it runs inside `ApplyStyle` BEFORE any PostHook
  shrink. Since v3.177 `Layout.lua` replaces the class method with a
  scale-normalized version (dims / `flipCard:GetScale()`), installed for every
  ActionButton incl. clones; after resizing a FlipCard still re-call it (or
  `applySwapAnimStyleLocal`), or the flip animation interpolates to the old size.
- `PlayUltimateReadyAnimations`: while `g_activeWeaponSwapInProgress` the
  burst (and its OnPlay sound) is skipped — only the silent loop starts; and
  since the loop is LOOP_INDEFINITELY, later burst attempts are blocked while
  it plays. Deterministic swap-to-ready sound = call `nb:UpdateUltimateMeter()`
  ~50ms after the swap animation completes and let native decide.
- `EVENT_KEYBIND_DISPLAY_MODE_CHANGED` (NOT `EVENT_INTERFACE_SETTING_CHANGED`)
  fires for the Keybind Display Mode setting (it lives in the Gameplay panel
  but is stored as SETTING_TYPE_GAMEPAD > GAMEPAD_SETTING_KEYBIND_DISPLAY_MODE).
  Full label-refresh chain: keybindingutils.lua registers labels for
  KEYBINDING_SET/CLEARED/LOADED, GAMEPAD_PREFERRED_MODE_CHANGED,
  INPUT_TYPE_CHANGED, KEYBIND_DISPLAY_MODE_CHANGED.
- Weapon-swap fires EVENT_ACTION_SLOTS_ACTIVE_HOTBAR_UPDATED **multiple
  times** per swap (first didActiveHotbarChange=true, rest false). Any
  per-swap logic must gate on the parameter (the 7x stacked sound bug).
- `ZO_Keybindings_ShouldShowGamepadKeybind()` is the correct gamepad-keybind
  visibility check (gamepad UI mode alone is NOT enough — there is a separate
  keybind display setting).
- `GetAbilityCost` does not exist; use `GetSlotAbilityCost(slot, mechanic,
  hotbar)` (what native `UpdateCurrentUltimateMax` uses).
- Lua 5.1: no `\x` escapes in string literals; `#` on holey tables (keys
  3-8) returns an implementation-defined border — can be 8! Never use `#`/
  numeric-for on non-sequential tables; iterate explicit key ranges or
  `ipairs` over a wrapper.
- Destruction-staff ability icons follow the CURRENT weapon (game bug), even
  the abilityId readback changes; memory keyed by hotbar:slot with texture
  capture-while-active is the workaround (abilityId comparison is useless).
- `ZO_PostHook` on a method that our own hook chain re-invokes WILL recurse
  (ApplyStyle → our hook → ApplySwapAnimationStyle → our hook → ...) —
  re-entrancy latch required.
- **Scale semantics (measured in game, v3.177)**: child controls inherit the
  parent's scale (`inheritScale`), effective = parent x own. `GetDimensions/
  GetWidth/GetHeight` return scale-INCLUDED screen values; `GetScale()` on a
  child returns the EFFECTIVE scale (own = effective / parent's effective);
  anchor offsets inside a scaled parent scale with it (bar-local units);
  `SetScale` keeps the anchored point fixed (a bottom-anchored bar grows
  upward). Normalize every measurement before feeding it to a control inside
  the bar: `GetDimensions() / GetScale()` (`Layout#M.localDims`). Alpha 0 still
  hit-tests, hidden does not (the drag handle relies on it);
  `InsertChildBefore(control, firstChild)` puts a control below its siblings
  in hit order.
- **Button self-text under scale (measured v3.177, weapon swap 52x58)**: a
  Button's OWN text does not follow control scale the way Labels do - its
  vertical center drifts (h/4)(s-1) local px (7 px at 150%), size is fine.
  `SetNormalOffset/SetPressedOffset` move ONLY that text (the state texture
  and the visible ring stay put) with gain s^2. Fitted (three points, 100%
  and 150%): screen_center = (h/4)s + s^2(n - 2.5) for native n=17; to center:
  n(s) = 2.5 + 14.5/s (17 at 100%, 12.2 at 150%, 9.75 at 200%) - implemented
  in `Layout.applySwapTextOffset`. Do NOT add a replacement Label: hiding the
  engine text via font colors does not work and a second digit is wrong by
  design. `NormalOffset` is NOT the visible ring's position (ring and native
  digit are both centered on the control) - measure before deriving geometry
  from template offsets.
- **Native size reads that break under bar scale** (actionbutton.lua): `SetCooldownPercentComplete`
  sizes/positions the cooldown edge from `icon:GetDimensions()`, and `SetUltimateMeter` sets the
  keyboard charge bar height from `slot:GetHeight()` - both scale-included. Layout replaces the
  first with a local-dims version and PostHooks the second (state at scale 1 is identical to native).
- **Mixed-size residue after a platform switch is real and recurring** (N3: slot=50, FlipCard=61 on
  keyboard): the native chain is sometimes incomplete and the bounce animation's end size is the
  gamepad constant (actionbutton.lua:633). `guardNativeFlipSize` (heartbeat, non-static presets)
  re-applies the template when a visible native slot's FlipCard local width differs from the platform
  value and no animation is playing.

### Debugging methodology (enforced by the maintainer, for good reason)

1. NEVER patch from theory. Read the esoui source (local dump at
   `C:\Users\Cloudor\Downloads\eso-ui-src\`, full repo via zread/GitHub
   `esoui/esoui`) or demand a dump first.
2. `/adrbackbar` prints one-line-per-slot sizes (D3/D8/N3/N8), keybind label
   states (KB3-8, Q), and activation-highlight queries. Extend it rather than
   adding chat spam.
3. For "who changed this state" questions, wrap the suspect global
   (`PlaySound`, `ApplyTemplateToControl`) with a before/after comparator +
   `debug.traceback()` — one reproduction identifies the culprit chain. The
   C-internal path will NOT show; that's itself diagnostic evidence.
4. A "state that needs constant re-assertion" is a design smell — the correct
   fix is usually structural (re-parent / template selection / disarm), not
   another re-assertion site.
5. Each fix commit must state its blast radius in the message; if you touched
   a template application site, enumerate every consumer of the state that
   template resets.
