# Changelog

## [0.1.0] — 2026-12-06 — "Factory Core"
### Fixed (found by the 90-day economy lab)
- Throughput loss with large steps or small storage: a station could only use
  what was in its input buffer at the start of a step, so output per step was
  capped at one buffer. Late-game 8 h offline credit was ~1.5-5 % of the
  intended value; live play lost ~10 % with level-1 storage. Replaced with a
  three-pass flow step; regression tests added (step sizes 0.1/1/10/60 s,
  late-game offline, all factories vs analyzer). Offline 8 h replay now takes
  ~0.1 s instead of ~0.35 s on desktop.

### Added
- Godot 4.7.2 project (portrait, mobile renderer), autoload architecture.
- Factory Simulation Engine: real material flow (supply → machines → dock),
  input/output ratios, finite buffers, demand-driven raw purchasing, energy
  demand vs grid capacity with proportional throttling, cash never negative,
  fixed 0.1 s timestep; flow step that is step-size independent (also used
  for the offline replay with up to 60 s steps).
- Shipping dock that sells the end product first and intermediate surplus with
  spare capacity (new machines are always additive).
- Wood Workshop with 8 stations; Metal Works and Food Plant data (engine-tested,
  hidden in UI).
- Machine levels 1–100 with 6 tiers and x2 milestones; bulk upgrade (x10).
- Manual tap operation and per-station operators (automation).
- Smart bottleneck analysis: live warnings (machine/raw/shipping/packaging,
  worker shortage, low power, storage full, no cash) and income predictions for
  upgrades, shared-bottleneck groups, power-bundled upgrades and unlocks.
- Warehouses (WIP, finished goods) and power grid upgrades.
- 21 main quests incl. interactive tutorial pointer.
- Offline Income Engine (8 h, 60 %, clock protection, welcome-back screen).
- Save Engine: atomic writes, SHA-256 checksum, backup rotation, corrupt-file
  quarantine and recovery, v1→v2 migration, save on pause/close/autosave.
- Isometric procedural art: animated saw, planer, CNC gantry, robot arm, paint
  mist, packaging press, log yard, trucks, tier trims/lights, effects.
- HUD, upgrades tab, quests tab, machine bottom sheet, settings (TR/EN,
  vibration, low-performance mode, reset), offline popup, toasts.
- Developer panel (debug builds only).
- Local analytics event log (no remote backend, no personal data).
- Headless test suite, economy simulation lab with 5 bot scenarios, report
  generator, screenshot tool, generated icons/feature graphic.
- Android export presets: debug APK (built), release AAB via Gradle.
