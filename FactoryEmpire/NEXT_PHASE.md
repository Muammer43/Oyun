# Next Phase

## Immediate (start of next session)
1. Read `/CLAUDE.md`, `PROJECT_STATE.md`, this file.
2. If a device/emulator is available: install `builds/FactoryEmpire_V0.1_debug.apk`
   (rebuild with BUILD_GUIDE §3) and check: launch, portrait lock, notch/safe area,
   tap a manual machine, pinch/drag camera, open every panel, change language,
   background the app ≥ 60 s and resume (offline popup), kill + relaunch (save),
   vibration toggle, low-performance mode; record FPS in the developer panel.
3. Re-run `tests/run_tests.gd` and the economy lab after any balance change.

## Finish V0.2 — Industrial World
- Logistics entities: forklifts between warehouse and line, robot carriers on
  later tiers, upgradeable truck fleet at the dock (visual + capacity link).
- Raw deliveries in truck batches (makes the raw-material store meaningful;
  re-enable its upgrade row), with analyzer + tests updated together.
- Warehouse buildings drawn in the world with fill gauges; tap → upgrade sheet.
- (done in 0.2.0-alpha: realistic machine models and tier stages.) Remaining
  visuals: factory expansion animation on unlock, per-machine idle/blocked
  poses, Metal/Food machine models when those factories open.
- Measure the factory view on a real phone (dev panel / capture reports
  `view_draw_avg_us`); if needed lower REDRAW_HZ or item counts.
- Object pooling for belt items if counts grow (current: ≤9 drawn per belt).

## V0.3 — Automation Revolution
- Worker categories with real effects (speed, efficiency, storage, energy,
  sales, maintenance) defined in JSON; managers that automate stations; the
  8 automation levels as an explicit progression track.
- Research Center with tech points earned from quests; bonuses combined
  multiplicatively per category with caps (document the formula in
  economy_rules.gd and test it).

## V0.4 — Factory Expansion
- Expose Metal Works and Food Plant (JSON + engine tests already exist):
  factory switcher/map, per-factory save blocks (save v3 migration), parallel
  simulation of owned factories, unlock requirements.

## V0.5 — Monetization (see MONETIZATION_REPORT.md)
- Check current Google Play / AdMob / UMP policies from official sources first.
- AdMob Godot plugin (Gradle build), test IDs in debug, reward callback
  idempotency, frequency engine with profiles A/B/C and tests, UMP consent,
  INTERNET permission, data-safety update.
