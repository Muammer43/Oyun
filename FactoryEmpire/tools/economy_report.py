#!/usr/bin/env python3
"""Turns reports/economy_sim.json (written by lab/economy_lab.gd) into charts
and ECONOMY_REPORT.md. All figures are SIMULATED bot players running the real
game logic - never real player analytics.

usage (from project root): python3 tools/economy_report.py
"""
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

SRC = "reports/economy_sim.json"
OUT_DIR = "reports/charts"
REPORT = "ECONOMY_REPORT.md"
COLORS = ["#2a78d6", "#e08a1e", "#3d9a50", "#a04fc4", "#c64545"]
SNAP_LABELS = {"900": "15 min", "3600": "1 h", "86400": "24 h", "604800": "7 d", "2592000": "30 d", "7776000": "90 d"}
STATION_ORDER = ["log_supply", "saw", "planer", "cnc", "assembly", "paint", "packer", "dock"]


def money(v):
    a = abs(v)
    for div, suf in [(1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")]:
        if a >= div:
            return ("-" if v < 0 else "") + "$%.2f%s" % (a / div, suf)
    return ("-" if v < 0 else "") + "$%.0f" % a


def dur(s):
    if s is None:
        return "—"
    if s < 120:
        return "%.0f s" % s
    if s < 7200:
        return "%.1f min" % (s / 60)
    if s < 172800:
        return "%.1f h" % (s / 3600)
    return "%.1f d" % (s / 86400)


def style(ax, title, ylabel, logy=True):
    ax.set_title(title, loc="left", fontsize=12, fontweight="bold", color="#222")
    ax.set_ylabel(ylabel, color="#555")
    ax.set_xlabel("simulated time (days, log scale)", color="#555")
    ax.set_xscale("log")
    if logy:
        ax.set_yscale("log")
    for s in ["top", "right"]:
        ax.spines[s].set_visible(False)
    ax.grid(True, which="major", color="#e5e5e5", linewidth=0.8)
    ax.tick_params(colors="#555")


def chart(data, key, title, ylabel, fname, logy=True):
    fig, ax = plt.subplots(figsize=(9, 4.8), dpi=110)
    for k, sc in enumerate(data["scenarios"]):
        xs = [max(p["t"], 1) / 86400 for p in sc["series"]]
        ys = [max(p[key], 1e-3) for p in sc["series"]]
        ax.plot(xs, ys, color=COLORS[k % len(COLORS)], linewidth=2, label=sc["id"])
    style(ax, title, ylabel, logy)
    ax.legend(frameon=False, fontsize=9)
    fig.tight_layout()
    path = os.path.join(OUT_DIR, fname)
    fig.savefig(path)
    plt.close(fig)
    return path


def main():
    data = json.load(open(SRC))
    os.makedirs(OUT_DIR, exist_ok=True)
    c1 = chart(data, "income_per_min", "Steady-state net income per minute", "$/min", "income_per_min.png")
    c2 = chart(data, "earned", "Cumulative cash earned", "$", "earned_total.png")
    c3 = chart(data, "levels", "Sum of machine levels", "levels", "machine_levels.png", logy=False)

    L = []
    L.append("# ECONOMY REPORT — Factory Empire V0.1\n")
    L.append("> **Simulated data.** Every number below comes from bot players running the real game "
             "logic (`FactorySim`, `BottleneckAnalyzer`, `QuestTracker`, `OfflineEngine`) in "
             "`lab/economy_lab.gd`. It is **not** player analytics and says nothing about real retention.\n")
    L.append("Generated: %s · Engine: %s · Horizon: %s days\n" % (data["generated"], data["engine"], int(data["days"])))
    L.append("## Scenarios\n")
    L.append("| id | play pattern | rewarded ads/day |")
    L.append("|---|---|---|")
    desc = {
        "no_ads_active": "30 min first session, then 4 sessions/day (15 min) — no ads",
        "ads_3_per_day": "same sessions + 3 rewarded ads/day (*planned* V0.5 rewards)",
        "ads_10_per_day": "same sessions + 10 rewarded ads/day (*planned* V0.5 rewards)",
        "once_per_day": "30 min first session, then one 10-min session per day",
        "always_online_max_automation": "never leaves, taps manual stations, buys continuously (upper bound)",
    }
    for sc in data["scenarios"]:
        L.append("| `%s` | %s | %d |" % (sc["id"], desc.get(sc["id"], ""), sc["ads_per_day"]))
    L.append("\nBot policy (all scenarios): claim quests; hire operators for manual stations first; then buy the "
             "action with the best *predicted income gain per dollar* using the in-game predictions "
             "(single upgrade, shared-bottleneck group upgrade, upgrade/unlock bundled with the power-grid levels "
             "it needs, unlock next machine weighted x2, grid). If the best option is unaffordable it buys the best "
             "affordable one when that is at least half as efficient. Rewarded ads, where present, double offline "
             "income at session start or give 2x production for 5 minutes. **Ads do not exist in the V0.1 build**; "
             "those rows quantify the planned reward design.\n")

    L.append("## Snapshot metrics\n")
    for sc in data["scenarios"]:
        L.append("### `%s`\n" % sc["id"])
        L.append("| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |")
        L.append("|---|---|---|---|---|---|---|---|---|")
        for k in ["900", "3600", "86400", "604800", "2592000", "7776000"]:
            s = sc["snapshots"].get(k)
            if not s:
                continue
            L.append("| %s | %s | %s | %s | %s | %d | %d | %d | %s |" % (
                SNAP_LABELS[k], money(s["cash"]), money(s["income_per_min"]), money(s["earned"]), money(s["spent"]),
                s["levels"], s["end_index"] + 2, s["quest"], s["bottleneck"]))
        L.append("")

    L.append("## Unlock timeline (time of first purchase)\n")
    keys = ["first_sale", "automate_saw", "automate_dock", "first_bottleneck_resolved", "unlock_planer",
            "unlock_cnc", "unlock_assembly", "unlock_paint", "unlock_packer"]
    L.append("| milestone | " + " | ".join("`%s`" % s["id"] for s in data["scenarios"]) + " |")
    L.append("|---|" + "---|" * len(data["scenarios"]))
    for k in keys:
        L.append("| %s | " % k + " | ".join(dur(s["milestones"].get(k)) for s in data["scenarios"]) + " |")
    L.append("")

    L.append("## Final machine levels (day %d)\n" % int(data["days"]))
    L.append("| station | " + " | ".join("`%s`" % s["id"] for s in data["scenarios"]) + " |")
    L.append("|---|" + "---|" * len(data["scenarios"]))
    for st in STATION_ORDER:
        L.append("| %s | " % st + " | ".join(str(s["final_levels"].get(st, 0)) for s in data["scenarios"]) + " |")
    L.append("")

    L.append("## Rewarded-ad advantage (planned design, simulated)\n")
    base = next((s for s in data["scenarios"] if s["id"] == "no_ads_active"), None)
    L.append("| scenario | ads used | cash attributed to ads | earned total | vs no-ads earned |")
    L.append("|---|---|---|---|---|")
    for sc in data["scenarios"]:
        if not sc["id"].startswith(("ads", "no_ads")):
            continue
        rel = ""
        if base:
            rel = "%+.1f%%" % ((sc["final"]["earned"] / max(base["final"]["earned"], 1) - 1) * 100)
        L.append("| `%s` | %d | %s | %s | %s |" % (sc["id"], sc["ads_used"], money(sc["ad_reward_cash"]),
                                                  money(sc["final"]["earned"]), rel))
    L.append("")

    L.append("## Stall points\n")
    for sc in data["scenarios"]:
        st = sc.get("stuck_since", -1)
        L.append("- `%s`: %s; last decision state: %s" % (
            sc["id"], ("no affordable action improved income from %s" % dur(st)) if st and st > 0 else "never fully stuck",
            sc.get("waiting_for", "")))
    L.append("")

    L.append("## Charts\n")
    for c in [c1, c2, c3]:
        L.append("![](%s)\n" % c)
    L.append(open("reports/economy_findings.md").read() if os.path.exists("reports/economy_findings.md") else "")
    open(REPORT, "w").write("\n".join(L))
    print("wrote", REPORT, "and charts in", OUT_DIR)


if __name__ == "__main__":
    main()
