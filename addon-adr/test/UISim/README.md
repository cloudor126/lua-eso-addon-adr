# UISim - headless simulator for ADR's UI modules

Runs the REAL addon sources (manifest order) inside a mock ESO UI/engine and
drives event sequences (heartbeat ticks, weapon swaps, platform switches,
companion state, menu changes) so state logic can be verified without the game.

```bash
lua test/UISim/run.lua                 # every scenario in scenarios/
lua test/UISim/run.lua single_ult      # named scenarios only
ADR_SIM_SRC=build/old_src/ActionDurationReminder/ lua test/UISim/run.lua   # another revision
```

Requires Lua 5.1 (`lua` from chocolatey) and the LuaLS ESO definitions
(`ADR_SIM_DEFS`, default `C:/Users/Cloudor/git/eso-addons/luals-defs/esoapi/`)
for the real constant and event codes. Exit code = number of failed tests.

## What is modelled faithfully

- Control geometry: anchors resolve in the parent's local space, child size is
  `dims x ownScale`, screen = local x parentScale, `SetScale` keeps the anchored
  point fixed (all measured in game, see AGENTS.md "Scale semantics").
- `SetEnabled(true)` re-shows a hidden control (HandleSlotChanged path).
- `ApplyStyle` applies template dims (keyboard 50/47, gamepad 64/61, ult
  70/67) and calls `ApplySwapAnimationStyle`; ult templates re-show decorations.
- Native `ApplyStyle` anchors per actionbar.lua KEYBOARD/GAMEPAD_CONSTANTS.
- Timeline semantics: first/last animation OnStop callbacks at 50%/100%,
  scale/alpha end values applied at the end; `zo_callLater`, 100ms heartbeat.
- LibAddonMenu options are captured: scenarios flip settings through the real
  `setFunc` (`H.menuSet(H.menu("Button Spacing"), 20)`).

## What is NOT modelled

Draw order, textures, mid-animation frames, engine quirks such as the native
platform chain leaving mixed-size residue, `inheritScale=false` hit testing.
Those stay in-game checks (visual only).

## Harness API (see harness.lua)

`H.reset{sv=, gamepad=, companion=, ticks=}` fresh world + addon load;
`H.tick(n)`, `H.swap()`, `H.gamepad(b)`, `H.companion(b)`;
`H.sv()`, `H.setSv(k,v)`, `H.menu(namePart)`, `H.menuSet(opt, v)`, `H.menuOrder()`;
`H.ctrl(name)`, `H.hidden(name)`, `H.ownHidden`, `H.scale`, `H.ownScale`,
`H.dims`, `H.localDims`, `H.rect`, `H.anchor(name)`, `H.onScreen(name)`,
`H.visibleUlts()`; `H.expect.eq/ne/near/truthy/falsy`; `H.test(name, fn)`.

Strict globals: an undefined global is an error (missing stubs surface instead of
being auto-mocked); optional third-party addon globals (FancyActionBar, Azurah,
BUI, ...) resolve to nil as in game.

## Discipline

Every state-logic fix (who hides/shows/anchors/scales a control) gets a
scenario that FAILS on the previous revision and passes on the fix
(`ADR_SIM_SRC` proves it). In-game verification is for visuals only.
