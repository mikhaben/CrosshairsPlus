# Slash commands and diagnostics

Chat commands open the settings, preview the crosshair, and report what the addon sees.

## Sub-features

- `settings`: `/chp` or `/crosshairsplus` opens the CrosshairsPlus settings category.
- `preview`: `/chp preview` toggles the crosshair at screen center without a target.
- `debug`: `/chp debug` toggles debug logging to chat; the setting persists.
- `diagnostics`: `/chp test` prints runtime state, the game's CPU profiler numbers for both addons,
  settings, nameplate options and warnings.
- `login`: the load message and nameplate warnings at login.

## How a user gets there

- Type the commands in chat. The About tab lists them.
- Settings also open from the game's Options → AddOns → CrosshairsPlus.

## Where it lives

- [SlashCmdList](../../CrosshairsPlus/Core.lua#L159): parses the subcommand; anything unknown opens
  settings.
- [PLAYER_LOGIN](../../CrosshairsPlus/Core.lua#L108): database merge, startup, load message,
  warnings.
- [ToggleDebug](../../CrosshairsPlus/Crosshair/Debug.lua#L29) and
  [RunDiagnostics](../../CrosshairsPlus/Crosshair/Debug.lua#L39).
- [OpenSettings](../../CrosshairsPlus/Settings/Init.lua#L29).

## How to prove it

Preconditions: the addon is deployed per [TESTING.md](../../test/TESTING.md) Launch.

- **Login.** `/reload`. Chat shows `CrosshairsPlus v<version> loaded. Type /crosshairsplus for
  options.` with the TOC's `## Version`.
- **Settings.** `/chp`: the options window opens on CrosshairsPlus with tabs General, Circle,
  Lines, Arrows, Range, Target Info, About. `/crosshairsplus` does the same.
- **Preview.** With no target, `/chp preview`: the crosshair appears at screen center and chat
  says `Crosshair forced to center of screen`. Again: it hides, `Crosshair hidden`.
- **Debug.** `/chp debug`: `Debug mode ENABLED`. Target a dummy: chat logs
  `PLAYER_TARGET_CHANGED -> …`. `/reload`: still enabled. `/chp debug` again: `Debug mode
  DISABLED`.
- **Diagnostics.** `/chp test`: a `— Diagnostics` header followed by Runtime, Target Filters,
  Visual, Lines, Arrows, Range, Target Info, Debug and Nameplate CVars sections. Under
  `--- CPU (ms per tick) ---`, `CrosshairsPlus` shows avg, recent, peak and `ticks over 1 ms`;
  `CrosshairsPlus_Range` shows the same once a target with range display on has loaded it, else
  `not loaded`.
- **Proof.** The chat log and a screenshot of the preview, per TESTING.md Artifacts.

Automated: none.

## Gotchas

- Any unrecognised subcommand opens settings, so a typo looks like success.
- Debug mode is saved; a run that turned it on turns it off before handing back.
- The CPU numbers come from `C_AddOnProfiler.GetAddOnMetric` (warcraft.wiki.gg), reset on
  `/reload`, and leave out mouse handlers such as OnClick and OnEnter.
