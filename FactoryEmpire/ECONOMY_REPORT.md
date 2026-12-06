# ECONOMY REPORT — Factory Empire V0.1

> **Simulated data.** Every number below comes from bot players running the real game logic (`FactorySim`, `BottleneckAnalyzer`, `QuestTracker`, `OfflineEngine`) in `lab/economy_lab.gd`. It is **not** player analytics and says nothing about real retention.

Generated: 2026-12-06T18:31:15 · Engine: 4.7.2-stable (official) · Horizon: 90 days

## Scenarios

| id | play pattern | rewarded ads/day |
|---|---|---|
| `no_ads_active` | 30 min first session, then 4 sessions/day (15 min) — no ads | 0 |
| `ads_3_per_day` | same sessions + 3 rewarded ads/day (*planned* V0.5 rewards) | 3 |
| `ads_10_per_day` | same sessions + 10 rewarded ads/day (*planned* V0.5 rewards) | 10 |
| `once_per_day` | 30 min first session, then one 10-min session per day | 0 |
| `always_online_max_automation` | never leaves, taps manual stations, buys continuously (upper bound) | 0 |

Bot policy (all scenarios): claim quests; hire operators for manual stations first; then buy the action with the best *predicted income gain per dollar* using the in-game predictions (single upgrade, shared-bottleneck group upgrade, upgrade/unlock bundled with the power-grid levels it needs, unlock next machine weighted x2, grid). If the best option is unaffordable it buys the best affordable one when that is at least half as efficient. Rewarded ads, where present, double offline income at session start or give 2x production for 5 minutes. **Ads do not exist in the V0.1 build**; those rows quantify the planned reward design.

## Snapshot metrics

### `no_ads_active`

| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |
|---|---|---|---|---|---|---|---|---|
| 15 min | $1.20K | $6.22K | $59.30K | $50.87K | 159 | 5 | 14 | cnc |
| 1 h | $210.87K | $11.52K | $487.87K | $189.76K | 224 | 5 | 14 | cnc |
| 24 h | $9.68M | $33.48K | $24.18M | $13.70M | 330 | 8 | 21 | packer |
| 7 d | $24.17M | $79.39K | $330.65M | $292.67M | 423 | 8 | 21 | packer |
| 30 d | $113.56M | $188.74K | $3.46B | $3.19B | 611 | 8 | 21 | packer |
| 90 d | $1.38B | $249.60K | $15.50B | $13.56B | 661 | 8 | 21 | packer |

### `ads_3_per_day`

| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |
|---|---|---|---|---|---|---|---|---|
| 15 min | $5.26K | $22.75K | $217.73K | $174.93K | 222 | 5 | 14 | cnc |
| 1 h | $303.38K | $16.66K | $852.77K | $431.72K | 251 | 6 | 16 | assembly |
| 24 h | $19.59M | $33.82K | $25.42M | $14.73M | 334 | 8 | 21 | packer |
| 7 d | $69.84M | $82.56K | $371.06M | $413.40M | 430 | 8 | 21 | packer |
| 30 d | $271.51M | $229.06K | $3.92B | $4.77B | 616 | 8 | 21 | packer |
| 90 d | $642.97M | $375.17K | $18.52B | $23.11B | 758 | 8 | 21 | packer |

### `ads_10_per_day`

| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |
|---|---|---|---|---|---|---|---|---|
| 15 min | $5.26K | $22.75K | $217.73K | $174.93K | 222 | 5 | 14 | cnc |
| 1 h | $313.44K | $17.04K | $1.05M | $596.62K | 259 | 6 | 16 | assembly |
| 24 h | $20.90M | $35.78K | $28.31M | $24.13M | 349 | 8 | 21 | packer |
| 7 d | $83.07M | $83.52K | $405.60M | $499.48M | 432 | 8 | 21 | log_supply |
| 30 d | $440.57M | $230.98K | $4.33B | $5.70B | 618 | 8 | 21 | packer |
| 90 d | $1.44B | $468.67K | $21.34B | $28.62B | 762 | 8 | 21 | packer |

### `once_per_day`

| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |
|---|---|---|---|---|---|---|---|---|
| 15 min | $1.20K | $6.22K | $59.30K | $50.87K | 159 | 5 | 14 | cnc |
| 1 h | $210.87K | $11.52K | $487.87K | $189.76K | 224 | 5 | 14 | cnc |
| 24 h | $3.32M | $11.52K | $4.30M | $189.76K | 224 | 5 | 14 | cnc |
| 7 d | $15.27M | $45.58K | $76.86M | $57.48M | 370 | 8 | 21 | packer |
| 30 d | $63.77M | $83.52K | $586.06M | $499.48M | 432 | 8 | 21 | log_supply |
| 90 d | $192.40M | $189.22K | $3.80B | $3.44B | 612 | 8 | 21 | packer |

### `always_online_max_automation`

| time | cash on hand | net income/min | cash earned (total) | spent | machine levels | active stations | quests done | bottleneck |
|---|---|---|---|---|---|---|---|---|
| 15 min | $1.20K | $6.22K | $59.30K | $50.87K | 159 | 5 | 14 | cnc |
| 1 h | $25.74K | $17.18K | $801.98K | $665.90K | 261 | 6 | 16 | assembly |
| 24 h | $2.34M | $44.88K | $54.07M | $49.35M | 367 | 8 | 21 | packer |
| 7 d | $8.11M | $138.48K | $782.03M | $740.18M | 579 | 8 | 21 | packer |
| 30 d | $411.96M | $232.90K | $7.58B | $6.87B | 620 | 8 | 21 | packer |
| 90 d | $1.09B | $471.55K | $38.54B | $35.85B | 765 | 8 | 21 | packer |

## Unlock timeline (time of first purchase)

| milestone | `no_ads_active` | `ads_3_per_day` | `ads_10_per_day` | `once_per_day` | `always_online_max_automation` |
|---|---|---|---|---|---|
| first_sale | 1 s | 1 s | 1 s | 1 s | 1 s |
| automate_saw | 0 s | 0 s | 0 s | 0 s | 0 s |
| automate_dock | 10 s | 10 s | 10 s | 10 s | 10 s |
| first_bottleneck_resolved | 10 s | 10 s | 10 s | 10 s | 10 s |
| unlock_planer | 40 s | 40 s | 40 s | 40 s | 40 s |
| unlock_cnc | 11.4 min | 6.3 min | 6.3 min | 11.4 min | 11.4 min |
| unlock_assembly | 4.0 h | 24.2 min | 20.1 min | 24.0 h | 39.0 min |
| unlock_paint | 4.0 h | 4.0 h | 4.0 h | 24.0 h | 79.2 min |
| unlock_packer | 14.0 h | 14.0 h | 9.0 h | 2.0 d | 12.1 h |

## Final machine levels (day 90)

| station | `no_ads_active` | `ads_3_per_day` | `ads_10_per_day` | `once_per_day` | `always_online_max_automation` |
|---|---|---|---|---|---|
| log_supply | 71 | 83 | 83 | 66 | 83 |
| saw | 86 | 100 | 100 | 80 | 100 |
| planer | 86 | 100 | 100 | 80 | 100 |
| cnc | 86 | 100 | 100 | 80 | 100 |
| assembly | 86 | 100 | 100 | 80 | 100 |
| paint | 86 | 98 | 100 | 80 | 100 |
| packer | 85 | 87 | 89 | 71 | 92 |
| dock | 75 | 90 | 90 | 75 | 90 |

## Rewarded-ad advantage (planned design, simulated)

| scenario | ads used | cash attributed to ads | earned total | vs no-ads earned |
|---|---|---|---|---|
| `no_ads_active` | 0 | $0 | $15.50B | +0.0% |
| `ads_3_per_day` | 270 | $6.19B | $18.52B | +19.5% |
| `ads_10_per_day` | 900 | $10.54B | $21.34B | +37.6% |

## Stall points

- `no_ads_active`: never fully stuck; last decision state: upgrade cost=1362429079 ratio=0.000001
- `ads_3_per_day`: never fully stuck; last decision state: upgrade cost=891742485 ratio=0.000001
- `ads_10_per_day`: never fully stuck; last decision state: upgrade cost=2143808532 ratio=0.000000
- `once_per_day`: never fully stuck; last decision state: upgrade cost=278779983 ratio=0.000002
- `always_online_max_automation`: never fully stuck; last decision state: upgrade cost=3011896633 ratio=0.000000

## Charts

![](reports/charts/income_per_min.png)

![](reports/charts/earned_total.png)

![](reports/charts/machine_levels.png)

## Findings (simulated bots, 90 days, after the flow-step fix)

**Lab-found engine bug (fixed).** The first 90-day run showed the
`always_online_max_automation` bot earning *less* than a 4-sessions/day bot.
The cause was a simulation defect: a station could only consume what was in its
input buffer at the start of a step, so output per step was capped at one
buffer's capacity. With large steps (offline replay used up to 10 s) and fast
late-game machines, 8 h offline credited only ~1.5-5 % of the intended income
and live play lost ~10 % with level-1 storage. `FactorySim.step` is now a
step-size-independent flow step; all numbers in this report come from the
fixed engine (tests: `test_step_size_independence_late_game_small_storage`,
`test_offline_late_game_small_storage`, `test_surplus_priority_matches_analyzer_on_all_factories`).

**Early pacing (first session).** Planer is bought at ~0.7 min, CNC at
~6-11 min; income ~6.2K/min at 15 min without ads. Tutorial quests finish in
the first ~2 minutes. This matches the brief's "first sale within a minute,
first new machine within minutes" goal on paper; it is not validated with
real players.

**Mid pacing.** Assembly and Paint (unlock $20K / $200K) arrive in the second
session (4 h mark for the 4-sessions/day pattern). With ads, Assembly comes
at 20-24 min; the always-online bot gets Assembly at 39 min and Paint at 79 min. Packer ($2M) arrives at ~9-14 h of calendar time for active
patterns, 2 days for once-per-day.

**Long term / content end.** All 21 main quests are done within the first day
for active patterns. Machine levels then climb slowly against the 1.12
cost growth; active+ads and always-online bots hit the level cap (100) on most
stations by day 90, the no-ads bot reaches ~86. Unspent cash at the end is
the bot saving for the next exponential upgrade, not a sink shortage. Without
prestige, research or a second factory (V0.3/V0.4/V0.6) there is no new goal
after the first week - this is the main content gap and is listed in
KNOWN_ISSUES.md.

**Planned rewarded-ad effect (design only, no ads in V0.1).** Over 90 days
total cash earned is +19 % with 3 ads/day and +38 % with 10 ads/day versus no
ads (the lab does not separate the share of the offline-doubling reward from
the 2x-for-5-min boost). It stays well under a 2x total advantage, which keeps
non-watchers competitive. Revisit caps in V0.5.

**Once-per-day players** earn ~25 % of the 4-sessions/day bot over 90 days; the
8 h offline cap (60 %) is the limiting factor. A longer cap via upgrades is a
candidate V0.6 lever.
