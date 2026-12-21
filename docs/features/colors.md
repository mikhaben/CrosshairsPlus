# Colors

The circle, glow, arrows and lines take one color from the active unit, chosen by the color mode.

## Sub-features

- `class` (default): class color for players, reaction color for NPCs.
- `reaction`: WoW's reaction colors for everyone.
- `custom`: the player's own enemy and friendly colors.
- `tapped`: gray for a unit another player has tagged.
- `neutral-threat`: a neutral mob turns hostile red once it has threat on the player.

## How a user gets there

- General tab → `Color Mode` (`Reaction`, `Class`, `Custom`), and in Custom mode `Enemy Color` and
  `Friendly Color`.
- Combat state changes the color by itself; it refreshes every `CONST.UPDATE_INTERVAL`.

## Where it lives

- [GetUnitColor](../../CrosshairsPlus/Crosshair/UnitLogic.lua#L106): mode, tapped and class
  checks.
- [GetReactionColor](../../CrosshairsPlus/Crosshair/UnitLogic.lua#L86): reaction and the neutral
  threat case.
- [ApplyColorToTextures](../../CrosshairsPlus/Crosshair/Attach.lua#L5): writes the color, only
  while the frame is shown.
- [OnUpdate](../../CrosshairsPlus/Crosshair/OnUpdate.lua#L5): recolors when the unit's color
  changes.

## How to prove it

Preconditions: Doctor in [TESTING.md](../../test/TESTING.md) passes; defaults; near training
dummies, a neutral (yellow) mob and another player.

- **Class.** Target another player with `Show on Friendly` and `Players` on: the crosshair has
  their class color.
- **Reaction.** Set `Color Mode` to `Reaction` and target a dummy: red. Target the neutral mob:
  yellow.
- **Neutral threat.** Attack the neutral mob. Within a fraction of a second the crosshair turns red.
- **Custom.** Set `Custom`, pick a blue `Enemy Color`: a dummy's crosshair is blue. The color
  pickers are greyed out in the other modes.
- **Switch.** Tab between a dummy and the neutral mob: each switch shows the new color at once,
  with no frame in the old color.
- **Proof.** A screenshot per step, per TESTING.md Artifacts.

Automated: none.

## Gotchas

- After attaching, the color is applied after the frame is shown, so a target switch recolors
  immediately; `ApplyColorToTextures` does nothing on a hidden frame.
- A target tapped by another player is gray in every mode. A solo player cannot set this up; it
  needs a second player tagging the mob first.
- A neutral mob stays reaction 4 after you attack it, so threat on it switches the color to
  hostile red.
- Since 12.1.x, `UnitClass` returns secret values for units whose identity is restricted, and a
  secret value cannot be a table key; class color checks `issecretvalue` first and falls back to
  reaction color.
