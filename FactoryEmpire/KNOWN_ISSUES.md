# Known Issues & Limitations — V0.1

## Not verified (no hardware available in the build environment)
- **Not run on a real Android device or emulator.** The debug APK builds,
  signs and verifies, but install/launch, touch input, safe-area handling,
  lifecycle (pause/resume offline credit), vibration and FPS on a phone are
  untested. First action of the next session with a device: install and run
  the checklist in NEXT_PHASE.md.
- Performance targets (60 FPS, battery, RAM) are **not** measured on devices.
  The 0.2.0-alpha art draws many more shapes; desktop-container script time
  for the late-game factory is ~2.5 ms per 30 Hz tick. A low-end phone may need
  low-performance mode (fewer details/items) until measured.
  Only desktop-container CPU timings of the simulation exist (TEST_REPORT.md).
- Screenshots are real Godot renders but via Mesa software OpenGL on Xvfb.

## Gameplay / balance
- Long-term content ends with the Wood Workshop: in the economy lab all main
  quests are done on day 1 and active bots reach the level cap (100) on most
  machines by day 90, with no new goal after the first week, because there is no
  prestige, research or second factory yet (V0.3/V0.4/V0.6). See ECONOMY_REPORT.md.
- Raw-material storage cannot be upgraded in the UI (demand-driven supply makes
  it irrelevant to output in V0.1). It becomes meaningful with batch truck
  deliveries planned for V0.2 logistics.
- Station-level "workers" and "managers" (V0.3) are represented only by the
  per-station operator (automation) purchase.
- Tech points and premium tokens are hidden (no source/sink yet).
- Quests are a single main chain; daily/weekly quests and achievements are V0.6.
- First machine operators are cheap, so an experienced player can skip most
  manual tapping within ~15 s; intentional, but revisit with playtests.

## Technical
- Analytics is a local in-memory/debug-file backend only; no Firebase.
- No sound (settings show "coming in V0.8").
- Only Turkish and English are present; de/es/pt/fr/ja are planned via the
  same JSON system (Japanese will need a CJK font).
- `Loc` picks the system language on first launch (tr → Turkish, everything
  else → English) until the player changes it in Settings.
- The release AAB in this session was signed with a **local test key** only to
  verify the Gradle pipeline; it must be rebuilt with the real upload key.
- Desktop: offline income is only credited on app start and on Android
  pause/resume; a desktop window losing focus keeps simulating normally.
- The save checksum detects corruption, not cheating (by design; purchases will
  be verified with Play Billing).
