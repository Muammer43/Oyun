#!/usr/bin/env python3
"""Builds TEST_REPORT.md from reports/test_results.json (written by tests/run_tests.gd)
plus the manually recorded build/visual checks in reports/manual_checks.json."""
import json, os
r = json.load(open("reports/test_results.json"))
m = json.load(open("reports/manual_checks.json")) if os.path.exists("reports/manual_checks.json") else {"checks": [], "not_done": []}
L = ["# TEST REPORT — Factory Empire V0.1\n",
     "Automated results are copied from `reports/test_results.json`, produced by actually running "
     "`godot --headless --path . --script res://tests/run_tests.gd` (%s, %s UTC).\n" % (r["engine"], r["date"]),
     "**Result: %d / %d tests passed, %d assertions, %d failed assertions.**\n" % (r["passed"], r["total"], r["checks"], r["failed_checks"])]
suites = {}
for t in r["results"]:
    suites.setdefault(t["suite"], []).append(t)
names = {"test_economy.gd": "Economy", "test_simulation.gd": "Production simulation", "test_bottleneck.gd": "Bottleneck analysis & predictions",
         "test_offline.gd": "Offline income", "test_save.gd": "Save system", "test_quests.gd": "Quests / tutorial", "test_performance.gd": "Performance (desktop CPU)"}
for s, tests in suites.items():
    L.append("## %s (`%s`)\n" % (names.get(s, s), s))
    L.append("| test | result | time |")
    L.append("|---|---|---|")
    for t in tests:
        L.append("| `%s` | %s | %.1f ms |" % (t["test"], "PASS" if t["passed"] else "**FAIL**", t["ms"]))
        for f in t["failures"]:
            L.append("| ↳ %s | | |" % f.replace("|", "/"))
    L.append("")
L.append("## Build & visual checks (performed in this session)\n")
L.append("| check | result |")
L.append("|---|---|")
for c in m["checks"]:
    L.append("| %s | %s |" % (c[0], c[1]))
L.append("\n## Not performed (and why)\n")
for c in m["not_done"]:
    L.append("- %s" % c)
open("TEST_REPORT.md", "w").write("\n".join(L) + "\n")
print("wrote TEST_REPORT.md")
