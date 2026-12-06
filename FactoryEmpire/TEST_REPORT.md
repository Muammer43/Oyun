# TEST REPORT — Factory Empire V0.1

Automated results are copied from `reports/test_results.json`, produced by actually running `godot --headless --path . --script res://tests/run_tests.gd` (4.7.2-stable (official), 2026-12-06T18:31:15 UTC).

**Result: 53 / 53 tests passed, 382 assertions, 0 failed assertions.**

## Economy (`test_economy.gd`)

| test | result | time |
|---|---|---|
| `test_upgrade_cost_is_geometric` | PASS | 0.2 ms |
| `test_rate_multiplier_monotonic_with_milestones` | PASS | 0.2 ms |
| `test_tiers` | PASS | 0.1 ms |
| `test_negative_balance_prevented` | PASS | 220.1 ms |
| `test_cannot_skip_unlock_order` | PASS | 0.3 ms |
| `test_level_cap` | PASS | 0.2 ms |
| `test_big_number_format` | PASS | 0.0 ms |
| `test_big_number_math_stays_finite` | PASS | 8.4 ms |

## Production simulation (`test_simulation.gd`)

| test | result | time |
|---|---|---|
| `test_initial_state` | PASS | 0.3 ms |
| `test_raw_material_consumption_and_conservation` | PASS | 25.3 ms |
| `test_machine_capacity_limit` | PASS | 42.4 ms |
| `test_storage_full_blocks_line` | PASS | 120.8 ms |
| `test_energy_shortage_throttles_not_stops` | PASS | 9.4 ms |
| `test_no_cash_stops_raw_purchase_safely` | PASS | 2.2 ms |
| `test_manual_station_needs_taps` | PASS | 8.0 ms |
| `test_automation_runs_continuously` | PASS | 25.4 ms |
| `test_full_wood_chain_conversion` | PASS | 477.7 ms |
| `test_fps_independence` | PASS | 614.8 ms |
| `test_other_factories_run_on_same_engine` | PASS | 200.7 ms |
| `test_save_roundtrip_of_sim` | PASS | 19.7 ms |
| `test_from_dict_sanitizes_bad_values` | PASS | 0.2 ms |
| `test_supply_is_demand_driven` | PASS | 12.2 ms |
| `test_step_size_independence_late_game_small_storage` | PASS | 1535.7 ms |
| `test_surplus_priority_matches_analyzer_on_all_factories` | PASS | 295.4 ms |

## Bottleneck analysis & predictions (`test_bottleneck.gd`)

| test | result | time |
|---|---|---|
| `test_analytic_throughput_matches_simulation` | PASS | 5825.1 ms |
| `test_identifies_bottleneck_station` | PASS | 0.5 ms |
| `test_bottleneck_considers_conversion_ratios` | PASS | 0.3 ms |
| `test_manual_station_reported_as_worker_shortage` | PASS | 0.3 ms |
| `test_warnings_power_and_storage` | PASS | 84.9 ms |
| `test_upgrade_prediction_matches_simulation` | PASS | 782.3 ms |
| `test_unlock_prediction_increases_income` | PASS | 0.4 ms |
| `test_tied_bottlenecks_group_prediction` | PASS | 0.4 ms |
| `test_new_machine_is_additive` | PASS | 525.6 ms |
| `test_dock_saturation_backs_up_line` | PASS | 490.3 ms |
| `test_energy_wall_bundle_prediction` | PASS | 0.9 ms |

## Offline income (`test_offline.gd`)

| test | result | time |
|---|---|---|
| `test_clock_protection` | PASS | 0.2 ms |
| `test_offline_income_uses_real_capacity_at_60_percent` | PASS | 34.0 ms |
| `test_offline_respects_storage_and_manual` | PASS | 45.9 ms |
| `test_offline_8h_performance` | PASS | 111.0 ms |
| `test_offline_late_game_small_storage` | PASS | 285.3 ms |

## Save system (`test_save.gd`)

| test | result | time |
|---|---|---|
| `test_encode_decode_roundtrip` | PASS | 0.5 ms |
| `test_write_and_read` | PASS | 1.9 ms |
| `test_checksum_detects_tampering` | PASS | 0.4 ms |
| `test_corrupt_main_recovers_from_backup` | PASS | 2.0 ms |
| `test_both_corrupt_reports_without_crash` | PASS | 0.5 ms |
| `test_migration_from_v1` | PASS | 0.4 ms |
| `test_newer_version_not_loaded_but_not_deleted` | PASS | 0.0 ms |
| `test_leftover_tmp_does_not_break_load` | PASS | 1.3 ms |

## Quests / tutorial (`test_quests.gd`)

| test | result | time |
|---|---|---|
| `test_tutorial_flow_is_completable_by_play` | PASS | 13.2 ms |
| `test_reward_only_once` | PASS | 0.3 ms |
| `test_all_quest_types_valid` | PASS | 0.3 ms |

## Performance (desktop CPU) (`test_performance.gd`)

| test | result | time |
|---|---|---|
| `test_sim_step_cost` | PASS | 3268.0 ms |
| `test_long_run_stability` | PASS | 6563.7 ms |

## Build & visual checks (performed in this session)

| check | result |
|---|---|
| Debug APK export (`Android Debug APK` preset, Godot 4.7.2 templates) | OK: builds/FactoryEmpire_V0.1_debug.apk, 57.9 MB (rebuilt after the flow-step fix); apksigner verify OK (Godot debug key); package com.nexusgamestudio.factoryempire, versionCode 1 / 0.1.0, minSdk 24, targetSdk 36, arm64-v8a + armeabi-v7a, only permission VIBRATE; tests/ and lab/ not packaged |
| Release AAB export (`Android Release AAB`, gradle build) | OK: builds/FactoryEmpire_V0.1_release.aab, 52.6 MB; jarsigner verify OK. Signed with a LOCAL TEST upload key only - not a production key, not uploaded anywhere |
| Headless game boot (all scenarios fresh/early/mid/late, EN + TR) | OK: no script errors or warnings in the log |
| Rendered screenshots (Xvfb + software OpenGL3) | OK: reports/shots/*.png - factory view, upgrades, quests, machine sheet, offline modal, settings, EN and TR |
| Turkish UI review of screenshots | OK: all visible strings translated, no overflow seen in 1080x1920 |
| Render stats, late scenario, software GL in a shared container | 34 FPS, 52.7 MB static memory, 55 nodes - container measurement only, NOT a device result |
| Audio in container | ALSA has no device in the container, Godot falls back to its dummy audio driver (the only ERROR line in the logs; not a game error) |
| Economy lab 90 days x 5 scenarios on the fixed engine | Completed; see ECONOMY_REPORT.md (simulated bots, not players) |

## Not performed (and why)

- Run on a real Android device (no device in this environment) - touch feel, FPS, memory, thermals and battery are unmeasured.
- Android lifecycle on device (background/foreground, process kill) - covered only by headless tests of the save/offline logic.
- Ad tests - V0.1 contains no ad SDK (planned for V0.5, test IDs only in debug).
- Purchase tests - no IAP in V0.1.
- Install-size and startup-time measurements on device.
