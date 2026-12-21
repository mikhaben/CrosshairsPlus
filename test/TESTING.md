# CrosshairsPlus — testability contract

Features and how to prove each: [docs/features/README.md](../docs/features/README.md).

## Unit

None. The addon only runs inside the World of Warcraft client, which has no headless runner.
`./check.sh` is the static gate (luacheck, the comment bans, the file cap, the style counts, the
feature-doc line links, the perf budgets and range cases below) and runs on every change.

## Performance benchmark

`test/perf/` loads the real addon and library files, in TOC order, into counting stubs of the WoW
API (`wow.lua`) and drives scenarios (`scenarios.lua`): rotating and static arrows at 144 fps, the
0.3 s tick with range, nameplate churn, target switching, a settings slider drag, the range code on
its own, `SPELLS_CHANGED`, and login. Needs only Lua 5.5 (`brew install lua`); `./check.sh` refuses
other versions, since the harness uses 5.3+ syntax and the byte budgets are measured on 5.5.

- `lua test/perf/bench.lua` — per scenario: Lua time per frame, tick or event, bytes allocated,
  and WoW API and widget calls by name. `--root <dir>` measures another checkout, `--only <name>`
  one scenario, `--reps <n>` the repetitions. The stubs model the 12.1.7 client, which has
  `C_PaperDollInfo.GetInventorySlotInfo` and no global `GetInventorySlotInfo`; `--slot-api both`
  adds the global back for 1.6.5 and older checkouts, whose range code calls it at load
  (`global` or `none` model other clients).
- `lua test/perf/bench.lua --login` — load time and memory per library and file.
- `lua test/perf/bench.lua --check` — runs in `./check.sh`; fails naming the scenario, the
  number and its ceiling when a hot path exceeds `test/perf/budgets.lua` (API, widget and event
  counts, bytes allocated). A deliberate rise updates the budget with the measured number in the
  commit message.
- `lua test/perf/range_cases.lua [tree]` — runs in `./check.sh`; boots the addon with range display
  on and asserts the range failure paths, each case named in its output. Lua errors the client
  would report are collected instead of stopping the run, and a case fails on any of them.
- `lua test/perf/equivalence.lua <treeA> <treeB> [steps] [seeds]` — replays seeded sessions
  (targets, nameplates, rapid re-adds, combat, every settings option, preview) on two checkouts and
  diffs what the frame and its 13 regions show after every frame (repeated frames are counted, not
  repeated), and every chat line from login on; exits 1 on any difference. Both inventory slot APIs
  exist in these worlds so a 1.6.5 checkout loads. With `CHP_DEBUG=1` both run with debug mode
  on, so the debug lines are compared too; the 1.6.5 line `LibRangeCheck-3.0 loaded on demand`
  matches its rename `Range estimate loaded on demand` and is counted as an accepted rename.
- `lua test/perf/range_compare.lua <tree with LibRangeCheck-3.0> <tree> [runs] [steps]` — asks
  the library and `CrosshairsPlus_Range` for the range in lockstep worlds for every class and
  the race variants, with both inventory slot APIs present, then a warrior whose items finish
  loading after the first build. It compares the brackets and the item ids each one asks, in
  order, and exits 1 on any difference. This is sampled stub coverage, not a proof for every
  client state. The library left the repository at 1.6.5, so take it from that release:
  `git archive abe0681 | tar -x -C /tmp/chp-base`.
- `test/perf/fixture_range.lua` is the spell and item range data the stubs answer range checks
  from, generated once from LibRangeCheck-3.0 minor 31 by `gen_fixture.lua`; it stays fixed so
  every checkout is measured against the same world. An item listed at different friendly and
  hostile ranges (166230, 156868) answers with the range for the target's side.

The stubs run on Lua 5.5, not the client's 5.1: times are a proxy, the call counts are exact, and
5.5 allocates for every concatenation longer than 40 bytes where 5.1 reuses an existing string.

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

- Every in-game behavior: no driver reaches the WoW client. `./check.sh` covers static rules and
  the stub-world perf budgets.
