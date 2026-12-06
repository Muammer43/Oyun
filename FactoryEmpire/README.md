# Factory Empire: Industrial Tycoon

**Nexus Game Studio — N02** · Android · Godot 4.7.2 · GDScript · Portrait · Single-player · Offline

Start with an old wood workshop and one saw. Buy logs, cut planks, ship them,
reinvest, automate, and grow a production line of eight stations whose every
product really flows through the simulation: storage fills, power runs short,
the slowest machine limits the line — and the game tells you exactly which
upgrade raises your income and by how much.

## Status: V0.1 "Factory Core" — playable
| Area | State |
|---|---|
| Factory simulation engine (real material flow, buffers, energy, cash) | ✅ |
| Wood Workshop: Log Supply → Saw → Planer → CNC → Assembly → Paint → Packaging → Dock | ✅ playable |
| Metal Works, Food Plant | data + engine tests only, **not in the UI yet** (V0.4) |
| Machine levels 1–100, 6 visual tiers, x2 milestones | ✅ |
| Manual operation by tapping, operators (automation) per station | ✅ |
| Smart bottleneck analysis + upgrade income predictions | ✅ (verified against the sim) |
| Warehouses (WIP, finished), power grid | ✅ |
| Main quests / interactive tutorial (21 quests) | ✅ |
| Offline income (8 h cap, 60 %, clock protection) | ✅ |
| Save engine (atomic, checksum, backup, recovery, migration) | ✅ |
| Isometric 2.5D view, animated machines, belts, trucks, effects | ✅ |
| Turkish + English | ✅ complete |
| Developer panel (debug builds only) | ✅ |
| Ads / IAP / Firebase / research / prestige / events / sound | ❌ later phases (see ROADMAP.md) |

## Quick start
```
cd FactoryEmpire
godot --headless --path . --import
godot --path .                                              # play on desktop (mouse = touch)
godot --headless --path . --script res://tests/run_tests.gd # run the test suite
```
Build instructions: [BUILD_GUIDE.md](BUILD_GUIDE.md). Architecture and rules for
contributors / future sessions: [../CLAUDE.md](../CLAUDE.md).

## Documents
- [PROJECT_STATE.md](PROJECT_STATE.md) — what exists, what was verified
- [TEST_REPORT.md](TEST_REPORT.md) — real test results
- [ECONOMY_REPORT.md](ECONOMY_REPORT.md) — simulated economy (bot players)
- [MONETIZATION_REPORT.md](MONETIZATION_REPORT.md) — ad/IAP plan (nothing integrated yet)
- [KNOWN_ISSUES.md](KNOWN_ISSUES.md) · [NEXT_PHASE.md](NEXT_PHASE.md) · [ROADMAP.md](ROADMAP.md) · [CHANGELOG.md](CHANGELOG.md)
- [ASSET_LICENSES.md](ASSET_LICENSES.md)

## Project layout
```
config/        economy.json, quests.json, factories/*.json   (all balance data)
core/          Config, Loc, Game autoloads; capture.gd (debug screenshot tool)
simulation/    factory_sim, bottleneck_analyzer, offline_engine
economy/       economy_rules (formulas), big_num (number display)
save_system/   save_manager
progression/   quest_tracker
analytics/     analytics (local backend)
ui/            main (HUD/panels), factory_view (iso renderer), ui_kit, dev_panel
scenes/        main.tscn
localization/  tr.json, en.json
assets/icons/  generated app icons
tests/         headless test suites + runner
lab/           economy simulation laboratory (bot players)
tools/         icon generator, economy report, screenshot script
reports/       test results, economy data/charts, screenshots
store/         Play Store graphics drafts
android/       Gradle build template (installed locally, not versioned)
```
