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
