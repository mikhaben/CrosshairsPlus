# CrosshairsPlus

## North star

A World of Warcraft addon that draws a customizable crosshair (circle, lines, arrows, range and
target info) on the current target's nameplate, so the player always sees which enemy they are
hitting. It stays light enough to run every frame in combat.

## Commands

- `./check.sh` — must pass before a commit. It runs `luacheck .` (config in `.luacheckrc`: a new
  WoW API the addon reads goes in `read_globals`, a global it writes goes in `globals`), the
  no-comments rules for Lua and frame XML (`ast-grep scan`, rules in `lint-rules/`), the
  1000-line cap per Lua file, and a style-count check: the arrow and circle dropdowns and the
  counts in README.md and MARKETING.md must match the textures in `CrosshairsPlus/Assets/`.
  Needs `brew install luacheck ast-grep`. Vendored `Libs/` are excluded.
- `./build.sh` — versioned zip in `build/` with both addon folders.
- `./deploy-local.sh` — build and install into the local AddOns folder (`WOW_ADDONS_DIR` in the
  gitignored `.env`, template `.env.example`).
- In game: there is no automated test suite. [test/TESTING.md](test/TESTING.md) has the deploy,
  `/reload`, doctor and evidence steps; each feature file has its in-game proof.

## Layout

Two addons ship in one zip. `CrosshairsPlus/` is the main addon; its load order is the file list in
`CrosshairsPlus/CrosshairsPlus.toc`, and each file may call only what earlier files defined at load
time. `CrosshairsPlus_Range/` is a LoadOnDemand sub-addon holding LibRangeCheck-3.0; `.pkgmeta`
uses `move-folders` to put both at the zip's top level.

What each feature does, where its code lives and how to prove it in game:
[docs/features/README.md](docs/features/README.md). Read the feature's file before changing it.

| Shared piece | Where |
| --- | --- |
| Defaults, DB merge, event dispatch, slash commands | `CrosshairsPlus/Core.lua` |
| The crosshair frame and its textures (`CrosshairsPlusFrame`); the `Core` layer stays first because every other region anchors to `$parent.Core` | `CrosshairsPlus/Crosshair.xml` |
| Runtime state, `CONST`, library references, font and anchor helpers | `Crosshair/State.lua` |
| Startup, `UpdateCrosshairVisuals`, target and nameplate event handlers | `Crosshair/Init.lua` |
| Per-frame updates | `Crosshair/OnUpdate.lua` |
| Settings panel (AceConfig tabs) | `CrosshairsPlus/Settings/` |
| Packaging and upload | `.github/workflows/release.yml`, `.pkgmeta` |
| Converting new textures | `CONVERT.md` |

## Namespace

Every file starts with `local _, CPlusNS = ...` (`AddonName` in place of `_` where the file uses
it). Hot modules cache `CPlusNS.state` and `CPlusNS.CONST` in locals.

| Key | Purpose |
| --- | --- |
| `CPlusNS.defaults` | Default settings, used for merge and reset (Core.lua) |
| `CPlusNS.db` | Live settings, `CrosshairsPlusDB` after `PLAYER_LOGIN` |
| `CPlusNS.state` | Runtime state, never persisted |
| `CPlusNS.CONST` | Read-only constants |
| `CPlusNS.LSM` | LibSharedMedia-3.0 |
| `CPlusNS.RC` | LibRangeCheck-3.0, `nil` until Range.lua loads the sub-addon |
| `CPlusNS.EventFrame` | The event frame; handlers are `function CPlusNS:EVENT_NAME(...)` |

Globals: `_G.CrosshairsPlus` (the namespace), `CrosshairsPlusFrame` (from Crosshair.xml) and
`CrosshairsPlusDB`.

## Rules

- A new persisted setting goes in `CPlusNS.defaults`, so `MergeDefaults` adds it to old saves.
  Runtime-only values go in `CPlusNS.state`.
- Every settings widget's `set` calls `CPlusNS.UpdateCrosshairVisuals()`, the one entry point that
  refreshes visuals.
- Debug output goes through `CPlusNS.Debug` / `CPlusNS.Debugf`, gated by `CPlusNS.db.debugMode`;
  no raw `print()`.
- Per-frame code allocates nothing: math functions and scratch variables are file-local, rotation
  settings are cached in `state.cached*` and refreshed on settings change, and color and range
  updates compare against `state.last*` before touching a texture. The four-arrow rotation in
  `UpdateArrowRotation` is unrolled on purpose; keep it unrolled. Color, range and target info
  update every `CONST.UPDATE_INTERVAL`, not every frame.
- OnUpdate only recolors. Showing and hiding the crosshair belongs to the event handlers.
- `Crosshair/Debug.lua` loads before `UnitLogic.lua`, so it checks hostility inline instead of
  calling `UnitLogic`'s helpers.
- A new texture follows `CONVERT.md` and goes in `CrosshairsPlus/Assets/` as the next `ArrowN` or
  `CircleN`; `./check.sh` names the dropdown or doc count that must change with it.

## Releasing

The flow is in the header of `.github/workflows/release.yml`. A GitHub ruleset on `main` requires
a pull request (work lands on `develop`, then a `develop` → `main` PR) and restricts `v*` tags to
admins. Pushing a `v*` tag publishes to CurseForge, Wago and GitHub Releases, so never push one
unless asked. Deploy needs both `CF_API_KEY` and `WAGO_API_KEY`.
