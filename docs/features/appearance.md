# Appearance

The player picks how the crosshair looks: a circle sized to the nameplate, four lines, four arrows
that can rotate, and the frame's scale, opacity and strata.

## Sub-features

- `circle` style (`Circle0`–`Circle5`), effect (none, shadow, glow) and size offset.
- `lines` on or off, start position and thickness.
- `arrows` style (`arrow0`–`arrow72` or none), distance, size, rotation, direction and speed.
- `frame` scale, opacity and strata.
- `reset` restores every setting to its default.

## How a user gets there

- `/chp`, then the Circle, Lines, Arrows and General tabs (`Frame Scale`, `Frame Opacity`,
  `Frame Strata (Rendering Layer)`, `Reset to Defaults`).
- `/chp preview` shows the crosshair at screen center without a target.

## Where it lives

- [UpdateCrosshairVisuals](../../CrosshairsPlus/Crosshair/Init.lua#L4): the one refresh every
  setting calls.
- [UpdateCircleStyle](../../CrosshairsPlus/Crosshair/Circle.lua#L4) and the circle sizing in
  [AttachToNameplate](../../CrosshairsPlus/Crosshair/Attach.lua#L45).
- [UpdateLineGap](../../CrosshairsPlus/Crosshair/Lines.lua#L32) and its neighbours in Lines.lua.
- [UpdateArrowStyle](../../CrosshairsPlus/Crosshair/Arrows.lua#L74),
  [UpdateArrowRotation](../../CrosshairsPlus/Crosshair/Arrows.lua#L18) and
  [RefreshRotationCache](../../CrosshairsPlus/Crosshair/Arrows.lua#L10).
- [Crosshair.xml](../../CrosshairsPlus/Crosshair.xml): the frame and every texture.

## How to prove it

Preconditions: Doctor in [TESTING.md](../../test/TESTING.md) passes; defaults; a training dummy
targeted.

- **Circle.** Circle tab: pick `Circle 3`, then `Circle Effect` `Glow`, then move `Circle Size` to
  `+40`. The circle changes shape, gains a glow, and grows past the nameplate edges.
- **Lines.** Lines tab: raise `Line Thickness`, then turn off `Show Crosshair Lines`. The lines
  thicken, then vanish while circle and arrows stay.
- **Arrows.** Arrows tab: pick `Arrow 72`, turn on `Rotate Counter-Clockwise`, raise the speed. The
  last arrow texture shows and the arrows circle the other way, faster. Pick `None`: the arrows go.
- **Frame.** General tab: `Frame Scale` and `Frame Opacity` change the whole crosshair.
- **Persist.** `/reload`. Every changed setting is still applied.
- **Reset.** General tab → `Reset to Defaults`, confirm. The crosshair returns to `Circle0` with a
  shadow and `Arrow 11` rotating clockwise.
- **Proof.** A screenshot after each step, per TESTING.md Artifacts.

Automated: none. `./check.sh` checks that the dropdowns and the style counts in README.md and
MARKETING.md match the textures.

## Gotchas

- OnUpdate only rotates arrows and recolors; a setting that changes shape or visibility takes
  effect through `UpdateCrosshairVisuals`, never per frame.
- Changing `Circle Size` resets `state.lastNameplateWidth`, otherwise the circle keeps its old size
  until the nameplate width changes.
- `/chp preview` parents the frame to the screen with the saved scale, opacity and strata; the next
  target change or settings change moves it back to a nameplate or hides it.
