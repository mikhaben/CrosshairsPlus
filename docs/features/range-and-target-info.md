# Range and target info

Two text lines around the circle: the estimated range to the unit in yards, and its name, or name
and level.

## Sub-features

- `range` shows a number (`40`), an open-ended range (`40+`) or a dash when the range is
  unknown, from the LoadOnDemand `CrosshairsPlus_Range` sub-addon.
- `target-info` shows `Name` or `Name - Level` (`??` for a hidden level).
- `text-style` for each line: font, size, anchor, X and Y offset, and `Use Crosshair Color`.

## How a user gets there

- `/chp` → Range tab (`Enable Range Display`) and Target Info tab (`Enable Target Info`,
  `Display Mode`).
- The Range tab exists only while `CrosshairsPlus_Range` is enabled in the AddOns list.

## Where it lives

- [UpdateRangeDisplay](../../CrosshairsPlus/Crosshair/Range.lua#L7): loads the sub-addon on first
  use, then writes the number only when it changes.
- [RefreshTargetInfoText](../../CrosshairsPlus/Crosshair/TargetInfo.lua#L4): the name and level
  text, set on attach.
- [UpdateRangePosition](../../CrosshairsPlus/Crosshair/Range.lua#L69) and
  [UpdateTargetInfoPosition](../../CrosshairsPlus/Crosshair/TargetInfo.lua#L51): font and anchor.
- [InitializeSettings](../../CrosshairsPlus/Settings/Init.lua#L3): leaves the Range tab out when
  the sub-addon is disabled.

## How to prove it

Preconditions: Doctor in [TESTING.md](../../test/TESTING.md) passes with `Range sub-addon: ON`;
defaults; a training dummy targeted.

- **Range.** Walk away from the dummy. The number above the circle grows in steps, in the
  crosshair's color.
- **Target info.** The text below the circle reads `<name> - <level>` (`??` when the level is
  hidden). Set `Display Mode` to `Name`: the level goes.
- **Style.** Range tab: change `Font Size` and `Anchor`, then turn off `Use Crosshair Color`. The
  number moves, resizes and turns white.
- **No sub-addon.** Disable `CrosshairsPlus_Range` in the AddOns list and `/reload`. The Range tab
  is gone, no number shows, and `/chp test` shows `Range sub-addon: OFF`. Re-enable it.
- **Proof.** A screenshot per step and the `/chp test` output, per TESTING.md Artifacts.

Automated: none.

## Gotchas

- Range is only an estimate in steps. `CrosshairsPlus_Range/RangeCheck.lua` is LibRangeCheck-3.0
  minor 31 cut to what the crosshair asks: retail only, no cache, no callbacks, one spellbook pass
  per rebuild. It always uses its own estimate and stays out of LibStub, so a LibRangeCheck-3.0 that
  another addon bundles, of any version, is neither used nor replaced.
  `lua test/perf/range_compare.lua <tree with the library> .` compares the brackets and the items
  asked with the library for every class in sampled stub worlds; that is coverage, not proof for
  every client state.
- The glove rule (a mage's or shaman's range changes with the hands slot) reads the slot id from
  `C_PaperDollInfo.GetInventorySlotInfo`, else the global `GetInventorySlotInfo` that 12.1.0
  removed; with neither, the rule is skipped.
- `Range.lua` checks `C_AddOns.GetAddOnEnableState`, loads `CrosshairsPlus_Range` on first use and
  caches `CPlusNS.RC`. If the sub-addon is missing, disabled, fails to load, or loads without a
  callable `GetRange` (a Lua error halfway through its files), range display stays off until the
  next `/reload`, target info keeps working, and debug mode says so once.
- Attaching to a nameplate writes a fresh range at once, so a target switch never shows the
  previous target's number. After that, range and target info colors update every
  `CONST.UPDATE_INTERVAL`, not every frame.
