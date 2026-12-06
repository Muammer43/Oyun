# CLAUDE.md — Factory Empire: Industrial Tycoon (Nexus Game Studio)

Read this first in every session, then `FactoryEmpire/PROJECT_STATE.md`,
`FactoryEmpire/KNOWN_ISSUES.md` and `FactoryEmpire/NEXT_PHASE.md`.

## What this is
Original Android idle/factory-management game. Godot **4.7.2 stable**, GDScript,
portrait 1080x1920 (canvas_items stretch, aspect expand), isometric 2.5D drawn
procedurally (no external art). Package `com.nexusgamestudio.factoryempire`
(provisional — must pass a name/ID availability check before publishing).
The Godot project lives in `FactoryEmpire/`.

## Architecture (keep it)
- `core/` autoloads: `Config` (loads JSON), `Loc` (JSON i18n), `Game` (owns the
  sim, fixed-timestep loop, actions, autosave, lifecycle, offline), plus
  `analytics/analytics.gd` (`Analytics`, local-only backend).
- `simulation/factory_sim.gd` — **the** production engine. Linear chain:
  `supply -> process stations -> sales dock`. Pure logic, no nodes, no
  rendering. Driven at `sim_dt` (0.1 s) by `Game`. `step(dt)` is a *flow
  step* (forward potential pass, price-ordered dock allocation, backward
  space pass), so results are independent of the step size: 0.1 s, 10 s and
  60 s steps give the same income (tested). Never go back to a per-step
  "use what is in the buffer" model: it capped output at one buffer per step
  and silently lost >90 % of late-game offline income.
- `simulation/bottleneck_analyzer.gd` — steady-state flow model that MUST mirror
  `FactorySim.step`. Every in-game prediction ("+$X/min") comes
  from it. Tests compare it against long simulation runs (3 % tolerance). If you
  change the sim, change the analyzer and run the tests.
- `simulation/offline_engine.gd` — replays offline time through the real sim
  (60 % efficiency, 8 h cap, clock-rollback gives 0 but never deletes progress).
- `economy/economy_rules.gd` — all balance formulas; numbers come from
  `config/economy.json` and `config/factories/*.json`. No magic numbers in code.
- `save_system/save_manager.gd` — envelope + SHA-256 checksum, atomic tmp→rename,
  `.bak` rotation, corrupt files quarantined (never deleted), versioned
  migrations (`CURRENT_VERSION`, `migrate()`).
- `progression/quest_tracker.gd` — main quests (first ones = tutorial).
- `ui/` — `main.gd` (HUD, tabs, machine sheet, modals; built in code),
  `factory_view.gd` (layout, depth-sorted cached static + 30 Hz dynamic layers,
  input, camera), `art/` (`Iso3D` shaded-3D painter, `MachineArt` per-machine
  models split into STATIC/DYNAMIC passes, `ProductArt` models by resource
  `shape`), `ui_kit.gd` (theme/icons),
  `dev_panel.gd` (debug builds only).
- `lab/economy_lab.gd` — bot players on the real logic → `reports/economy_sim.json`
  → `tools/economy_report.py` → `ECONOMY_REPORT.md`.

## Key design decisions (do not silently revert)
1. **Dock sells surplus**: end product first, then intermediate stock above a
   reserve (10 s of the next machine's need), most valuable first, in one shared
   capacity. Without this, unlocking a level-1 machine collapsed income.
2. **Supply is demand-driven**: buys raw only up to ~10 s of the first machine's
   consumption, so cash is not sunk into idle stock. Consequence: raw storage
   upgrades do not raise output → the raw store is not offered as an upgrade in
   V0.1 (it becomes meaningful with truck-batch logistics, see NEXT_PHASE).
3. **Energy shortage throttles proportionally** (factor = capacity/demand),
   never stops the factory.
4. **Predictions handle ties and the energy wall**: shared-bottleneck group
   upgrade and "upgrade/unlock + required grid levels" bundles.
5. Stations unlock strictly in chain order; new stations start manual (tap) and
   an operator ("automation") makes them continuous.
6. Balance values: station `upgrade_growth` 1.12, rate +20 %/level, x2 at
   levels 10/25/50/75/100. Tuned with the lab — rerun it after any change.

## Rules
- Never claim a test passed without running it. Never present simulated
  economy data as player analytics. Never claim device performance without a
  device measurement.
- No real ads, purchases, accounts or store publishing without the user.
- Ads (V0.5) must use test IDs in debug, reward only on the SDK reward callback,
  be idempotent per callback, and follow the frequency rules in the master brief.
- Unfinished factories/features must not be shown as working. Metal/Food JSON
  exist and are tested on the engine but are not exposed in the UI yet.
- Keep files data-driven; adding a factory must not require engine changes.

## Commands (from `FactoryEmpire/`)
```
godot --headless --path . --import                                   # first time / after adding scripts
godot --headless --path . --script res://tests/run_tests.gd          # tests -> reports/test_results.json
godot --headless --path . --script res://lab/economy_lab.gd -- --days=90   # economy lab
python3 tools/economy_report.py                                      # charts + ECONOMY_REPORT.md
GODOT=godot tools/shot.sh mid upgrades res://reports/shots/x.png     # real rendered screenshot (Xvfb)
godot --headless --path . --export-debug "Android Debug APK" builds/FactoryEmpire_V0.1_debug.apk
```
See `FactoryEmpire/BUILD_GUIDE.md` for SDK/template setup and release signing.
