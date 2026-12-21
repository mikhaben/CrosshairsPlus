# Target tracking

The crosshair sits on the nameplate of the unit the player is attacking and disappears when there
is none.

## Sub-features

- `hard-target` follows the player's target.
- `action-targeting` follows the soft enemy target when no hard target qualifies.
- `filters` choose which units get a crosshair: enemy or friendly, players, NPCs, critters.
- `nameplate-attach` parents the frame to the unit's nameplate and sizes the circle to it.
- `melee-debounce` delays a re-attach when a nameplate is removed and re-added within 0.1 s.
- `nameplate-warnings` tell the player which WoW nameplate options the filters need.

## How a user gets there

- Target a unit: click it, Tab, or any targeting keybind.
- Soft enemy: General tab → `Enable Action Targeting`, with WoW's own soft enemy targeting on.
- Filters: General tab → `Show on Enemy`, `Show on Friendly` and their `Players`, `NPCs`,
  `Critters (trivial creatures)` toggles.
- Warnings: chat at login, and the orange text at the top of the General tab.

## Where it lives

- [GetActiveUnit](../../CrosshairsPlus/Crosshair/UnitLogic.lua#L76): hard target first, then
  `softenemy`.
- [ShouldShowCrosshair](../../CrosshairsPlus/Crosshair/UnitLogic.lua#L7): the filters; dead units
  never qualify.
- [RefreshActiveUnit](../../CrosshairsPlus/Crosshair/Attach.lua#L160) and
  [AttachToNameplate](../../CrosshairsPlus/Crosshair/Attach.lua#L45): pick the unit, attach or hide.
- [NAME_PLATE_UNIT_ADDED](../../CrosshairsPlus/Crosshair/Init.lua#L111) and
  [NAME_PLATE_UNIT_REMOVED](../../CrosshairsPlus/Crosshair/Init.lua#L154): nameplates coming and
  going, with the debounce.
- [UNIT_FACTION](../../CrosshairsPlus/Crosshair/Init.lua#L97): re-runs the filters when the target
  becomes attackable or stops being attackable.
- [CheckNameplateCVars](../../CrosshairsPlus/Crosshair/UnitLogic.lua#L44): the warning text.

## How to prove it

Preconditions: Doctor in [TESTING.md](../../test/TESTING.md) passes; defaults (General tab →
`Reset to Defaults`); standing near training dummies and a friendly guard in a capital city.

- **Hard target.** Target a dummy. The circle, lines and arrows sit on its nameplate. Clear the
  target with Escape: the crosshair disappears.
- **Switch.** Tab to a second dummy. The crosshair moves to it at once, with no frame on the old
  one.
- **Friendly filter.** Target the guard: no crosshair. Turn on `Show on Friendly` and its `NPCs`
  toggle: the guard gets a crosshair (WoW's friendly NPC nameplates must be on).
- **Action targeting.** Turn on `Enable Action Targeting` and WoW's soft enemy targeting, clear the
  hard target and face a dummy: the crosshair follows the soft target. Hard-target another dummy:
  the crosshair goes to the hard target.
- **Hostility change.** With `Show on Friendly` off, target a friendly player and start a duel with
  them. No crosshair before the countdown ends; it appears when the duel starts and goes when it
  ends.
- **Melee range.** Hard-target a dummy, stand in melee range and swing the camera. The crosshair
  stays put; with `/chp debug` on, chat may show `Rapid nameplate cycle detected — debouncing
  attach`.
- **Warnings.** Turn off WoW's enemy nameplates, `/reload`: chat shows `WoW nameplates disabled
  for: Enemy Units`, and the General tab shows the same line. Turn them back on.
- **Proof.** One screenshot per step and the chat log, per TESTING.md Artifacts.

Automated: none.

## Gotchas

- The hard target always wins over the soft enemy.
- The filters run on target change and again when the target's attackability changes
  (`UNIT_FACTION`): an NPC that turns hostile mid-quest, or a duel opponent, gains or loses the
  crosshair without retargeting.
- `AttachToNameplate` re-checks that the nameplate belongs to the active unit, and never parents to
  a forbidden nameplate (instances, protected frames); it hides the crosshair instead. Lookups pass
  `includeForbidden` (the second argument `true`) so instance nameplates are found.
- In melee range nameplates are removed and re-added rapidly. An add that follows a removal within
  `RAPID_THRESHOLD` is debounced; otherwise the crosshair attaches at once.
- `NAME_PLATE_UNIT_ADDED` and `NAME_PLATE_UNIT_REMOVED` are registered only while there is an
  active unit (`RefreshActiveUnit` switches them), and `UNIT_FACTION` only for `target`, so
  nameplates and faction changes in a big pull reach the addon only when they can matter.
- Without a nameplate there is no crosshair: a target whose nameplate is off-screen or disabled in
  WoW's options shows nothing, which is not a bug in the addon.
