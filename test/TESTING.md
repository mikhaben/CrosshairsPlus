# CrosshairsPlus — testability contract

Features and how to prove each: [docs/features/README.md](../docs/features/README.md).

## Unit

None. The addon only runs inside the World of Warcraft client, which has no headless runner.
`./check.sh` is the static gate (luacheck, the comment bans, the file cap, the style counts) and
runs on every change.

## Targets

### wow-retail

Platform: World of Warcraft retail client, macOS or Windows
Driver: manual, by the user in game. No test playbook covers the WoW client.

**Launch** — `./deploy-local.sh` builds the zip and copies both addon folders into
  `WOW_ADDONS_DIR` (set in the gitignored `.env`, template `.env.example`). Then log in, or
  `/reload` if the client is running. Ready when chat shows `CrosshairsPlus v<version> loaded.`
**Doctor** — `/chp test`: the header version equals `## Version` in
  `CrosshairsPlus/CrosshairsPlus.toc`, `Frame: ON`, `Range sub-addon: ON` unless the run tests
  without it, and no `--- Warnings ---` section.
**Auth** — not applicable; the user's own logged-in character.
**Seed / reset** — General tab → `Reset to Defaults`, confirm.
**Fixture** — training dummies in a capital city stand in for hostile targets, a city guard for a
  friendly NPC, any neutral (yellow) mob for reaction changes. None: a mob tapped by another
  player needs a second player, and forbidden nameplates need an instance.
**Routes** — `/chp` opens settings; tabs General, Circle, Lines, Arrows, Range, Target Info, About.
  `/chp preview` shows the crosshair without a target.
**Handles** — option labels (`name = "…"`) in `CrosshairsPlus/Settings/*Tab.lua`, and the slash
  subcommands in `CrosshairsPlus/Core.lua`.
**Run** — none automated.
**Artifacts** — `/chatlog` writes chat, including `/chp test` and debug lines, to
  `_retail_/Logs/WoWChatLog.txt`; Print Screen saves to `_retail_/Screenshots/`. Copy what the
  task needs into the task's temp directory.
**Cleanup** — `/chatlog` again to stop logging, `/chp debug` off if the run turned it on, and
  `Reset to Defaults` if the run changed settings the user wants back.
**Evidence standards** — drive the settings panel and slash commands as a player would; prove a
  setting by what the crosshair shows on a real nameplate, then `/reload` for persistence; a chat
  line is proof of a message, not of what is drawn.

## Decisions and learned rules

- Agents cannot drive this target. An agent's report lists the in-game steps from the affected
  feature files as not run, for the user to run after `/reload`.

## Not covered

- Every in-game behavior: no driver reaches the WoW client. `./check.sh` covers only static rules.
