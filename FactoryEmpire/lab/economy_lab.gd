extends SceneTree
## Economy Simulation Laboratory.
##
##   godot --headless --path . --script res://lab/economy_lab.gd [-- --days=90]
##
## Bot players play the REAL game logic (FactorySim, BottleneckAnalyzer,
## QuestTracker, OfflineEngine) with simple, documented policies. Output:
## reports/economy_sim.json, turned into charts + ECONOMY_REPORT.md by
## tools/economy_report.py. These are simulated players, NOT player analytics.
##
## Rewarded-ad scenarios model the *planned* V0.5 rewards (offline x2,
## production x2 for 5 min). Ads do not exist in the V0.1 build.

const SNAPSHOTS := [900.0, 3600.0, 86400.0, 7.0 * 86400.0, 30.0 * 86400.0, 90.0 * 86400.0]

var econ: Dictionary
var fdef: Dictionary
var qcfg: Dictionary


func _initialize() -> void:
	econ = _json("res://config/economy.json")
	fdef = _json("res://config/factories/wood_workshop.json")
	qcfg = _json("res://config/quests.json")
	var days := 90.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			days = float(a.substr(7))
		if a.begins_with("--only="):
			only = a.substr(7)
	var scenarios := [
		{"id": "no_ads_active", "sessions": [[0.0, 30.0], [4.0, 15.0], [9.0, 15.0], [14.0, 15.0]], "ads_per_day": 0},
		{"id": "ads_3_per_day", "sessions": [[0.0, 30.0], [4.0, 15.0], [9.0, 15.0], [14.0, 15.0]], "ads_per_day": 3},
		{"id": "ads_10_per_day", "sessions": [[0.0, 30.0], [4.0, 15.0], [9.0, 15.0], [14.0, 15.0]], "ads_per_day": 10},
		{"id": "once_per_day", "sessions": [[0.0, 10.0]], "ads_per_day": 0, "first_session_min": 30.0},
		{"id": "always_online_max_automation", "continuous": true, "ads_per_day": 0},
	]
	var out := {"generated": Time.get_datetime_string_from_system(true), "engine": Engine.get_version_info()["string"],
		"days": days, "note": "Simulated bot players on the real game logic. Not real player data.", "scenarios": []}
	for sc in scenarios:
		if only != "" and sc["id"] != only:
			continue
		var t0 := Time.get_ticks_msec()
		var r := run_scenario(sc, days * 86400.0)
		r["wall_ms"] = Time.get_ticks_msec() - t0
		out["scenarios"].append(r)
		print("%-30s done in %5d ms  final cash %s  income/min %s  unlocks %s" % [sc["id"], r["wall_ms"],
			BigNum.money(r["final"]["cash"]), BigNum.money(r["final"]["income_per_min"]), str(r["milestones"].keys().size())])
	var f := FileAccess.open("res://reports/economy_sim.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	quit()


static func _json(p: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(p))


# ------------------------------------------------------------------ bot

class Bot:
	var sim: FactorySim
	var quests: QuestTracker
	var spent := 0.0
	var purchases := 0
	var milestones := {}
	var t := 0.0
	var tap_acc := 0.0
	var stuck_since := -1.0
	var waiting_for := ""

	func mark(key: String) -> void:
		if not milestones.has(key):
			milestones[key] = t

	func _buy(action: Callable, label: String) -> bool:
		var before := BottleneckAnalyzer.analyze(sim)
		var cash0 := sim.cash
		if not action.call():
			return false
		var after := BottleneckAnalyzer.analyze(sim)
		if int(before["bottleneck"]) >= 0 and int(after["bottleneck"]) != int(before["bottleneck"]) \
				and float(after["income_per_sec"]) > float(before["income_per_sec"]) * 1.0001:
			sim.stats["bottlenecks_resolved"] = int(sim.stats["bottlenecks_resolved"]) + 1
			mark("first_bottleneck_resolved")
		spent += cash0 - sim.cash
		purchases += 1
		mark(label)
		return true

	## Human-like tapping on manual stations (about 2 taps per second).
	func taps(dt: float) -> void:
		tap_acc += dt
		while tap_acc >= 0.5:
			tap_acc -= 0.5
			var best := -1
			var best_c := 1e9
			for i in sim.station_count():
				var s: Dictionary = sim.stations[i]
				if s["unlocked"] and not s["automated"] and float(s["charge"]) < best_c:
					best_c = float(s["charge"])
					best = i
			if best >= 0 and best_c < 3.0:
				sim.tap_station(best)

	func decide() -> void:
		for _k in 40:
			while quests.can_claim(sim):
				quests.claim(sim)
				mark("quest_" + String(quests.quests[quests.main_index - 1]["id"]))
			if not _decide_once():
				break

	func _decide_once() -> bool:
		# 1) operators for manual stations are always worth it
		for i in sim.station_count():
			if sim.stations[i]["unlocked"] and not sim.stations[i]["automated"]:
				if sim.can_automate(i):
					return _buy(func(): return sim.automate_station(i), "automate_" + String(sim.sdef(i)["id"]))
				return false   # save up for it
		# 2) quest-required infrastructure
		var q := quests.current()
		match String(q.get("type", "")):
			"warehouse_level":
				var cat := String(q["category"])
				if sim.can_upgrade_warehouse(cat):
					return _buy(func(): return sim.upgrade_warehouse(cat), "warehouse")
			"grid_level":
				if sim.can_upgrade_grid():
					return _buy(func(): return sim.upgrade_grid(), "grid")
		# 3) best return on investment using the in-game predictions
		var cands := []   # [ratio, cost, action, label]
		var base_inc := float(BottleneckAnalyzer.analyze(sim)["income_per_min"])
		var end_idx := sim.end_station_index()
		for i in sim.station_count():
			if not sim.stations[i]["unlocked"] or (sim.is_process(i) and i > end_idx):
				continue
			if int(sim.stations[i]["level"]) >= sim.level_cap():
				continue
			var idx := i
			var gain := float(BottleneckAnalyzer.analyze(sim, {"level": {i: int(sim.stations[i]["level"]) + 1}})["income_per_min"]) - base_inc
			var cost := sim.upgrade_cost(i)
			if gain > 0.0:
				cands.append([gain / cost, cost, func(): return sim.upgrade_station(idx), "upgrade"])
			# same upgrade together with the grid levels it needs (energy wall)
			var wp := BottleneckAnalyzer.predict_upgrade_with_power(sim, i)
			if int(wp["grid_levels"]) > 0 and float(wp["gain"]) > 0.0:
				var cw := cost + float(wp["grid_cost"])
				var gl := int(wp["grid_levels"])
				cands.append([float(wp["gain"]) / cw, cw, func():
					for _g in gl:
						if not sim.upgrade_grid():
							return false
					return sim.upgrade_station(idx), "upgrade_with_grid"])
		var grp := BottleneckAnalyzer.predict_group_upgrade(sim)
		if grp["stations"].size() > 1 and float(grp["gain"]) > 0.0:
			var sts: Array = grp["stations"]
			cands.append([float(grp["gain"]) / float(grp["cost"]), float(grp["cost"]), func():
				for j in sts:
					if not sim.upgrade_station(int(j)):
						return false
				return true, "upgrade_group"])
		var nl := sim.next_locked_index()
		if nl >= 0:
			var g2 := float(BottleneckAnalyzer.analyze(sim, {"unlock": nl, "automate": nl})["income_per_min"]) - base_inc
			var c2 := sim.unlock_cost(nl) + sim.automation_cost(nl)
			# unlocking opens long-term growth: weighted x2 against levels
			if g2 > 0.0:
				cands.append([2.0 * g2 / c2, sim.unlock_cost(nl), func(): return sim.unlock_station(nl), "unlock_" + String(sim.sdef(nl)["id"])])
			var up := BottleneckAnalyzer.predict_with_power(sim, {"unlock": nl, "automate": nl})
			if int(up["grid_levels"]) > 0 and float(up["gain"]) > 0.0:
				var ugl := int(up["grid_levels"])
				var uc := sim.unlock_cost(nl) + float(up["grid_cost"])
				cands.append([2.0 * float(up["gain"]) / (c2 + float(up["grid_cost"])), uc, func():
					for _g in ugl:
						if not sim.upgrade_grid():
							return false
					return sim.unlock_station(nl), "unlock_" + String(sim.sdef(nl)["id"])])
		if sim.grid_level < int(sim.econ["grid"]["max_level"]):
			var g3 := float(BottleneckAnalyzer.analyze(sim, {"grid_level": sim.grid_level + 1})["income_per_min"]) - base_inc
			if g3 > 0.0:
				cands.append([g3 / sim.grid_upgrade_cost(), sim.grid_upgrade_cost(), func(): return sim.upgrade_grid(), "grid"])
		if cands.is_empty():
			if stuck_since < 0.0:
				stuck_since = t
			waiting_for = "nothing improves income"
			return false
		stuck_since = -1.0
		cands.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
		var best: Array = cands[0]
		if sim.cash + 0.000001 >= float(best[1]):
			return _buy(best[2], best[3])
		# a player does not wait forever for the single best option: take the
		# best affordable action when it is at least half as efficient
		for c in cands:
			if float(c[0]) < float(best[0]) * 0.5:
				break
			if sim.cash + 0.000001 >= float(c[1]):
				return _buy(c[2], c[3])
		waiting_for = "%s cost=%.0f ratio=%f" % [best[3], float(best[1]), float(best[0])]
		return false


# ------------------------------------------------------------------ scenario

func run_scenario(sc: Dictionary, horizon: float) -> Dictionary:
	var sim := FactorySim.new()
	sim.setup(fdef, econ)
	var quests := QuestTracker.new()
	quests.setup(qcfg)
	var bot := Bot.new()
	bot.sim = sim
	bot.quests = quests
	var series := []
	var snapshots := {}
	var ads_used := 0
	var ad_cash := 0.0
	var offline_cash := 0.0
	var next_snap := 0
	var sample_every := 30.0
	var next_sample := 0.0
	var t := 0.0

	var record := func(tt: float):
		var a := BottleneckAnalyzer.analyze(sim)
		var lv := 0
		for s in sim.stations:
			lv += int(s["level"])
		return {"t": tt, "cash": sim.cash, "earned": float(sim.stats["earned_total"]), "spent": bot.spent,
			"income_per_min": float(a["income_per_min"]), "levels": lv, "end_index": sim.end_station_index(),
			"bottleneck": String(sim.sdef(int(a["bottleneck"]))["id"]) if int(a["bottleneck"]) >= 0 else "",
			"quest": quests.main_index, "grid": sim.grid_level, "energy_factor": sim.energy_factor}

	# Build the online timeline
	var online := []   # [start, end]
	if sc.get("continuous", false):
		online.append([0.0, horizon])
	else:
		var day := 0
		while day * 86400.0 < horizon:
			for s in sc["sessions"]:
				var start := day * 86400.0 + float(s[0]) * 3600.0
				var minutes := float(s[1])
				if day == 0 and float(s[0]) == 0.0 and sc.has("first_session_min"):
					minutes = float(sc["first_session_min"])
				online.append([start, minutes * 60.0 + start])
			day += 1

	var day_ads := {}
	for seg in online:
		var start: float = seg[0]
		var end: float = minf(seg[1], horizon)
		if start >= horizon:
			break
		# offline gap before this session
		if start > t:
			var gap := start - t
			var c := OfflineEngine.creditable_seconds(1.0, 1.0 + gap, econ)
			var credit := float(c["seconds"])
			# replay the credited time in chunks so snapshots land at the right time
			var rep := {"cash_gained": 0.0}
			var tt := t
			while credit > 0.0:
				var chunk := credit
				if next_snap < SNAPSHOTS.size() and SNAPSHOTS[next_snap] > tt and SNAPSHOTS[next_snap] - tt < chunk:
					chunk = SNAPSHOTS[next_snap] - tt
				var part := OfflineEngine.simulate(sim, chunk, econ)
				rep["cash_gained"] = float(rep["cash_gained"]) + float(part["cash_gained"])
				credit -= chunk
				tt += chunk
				while next_snap < SNAPSHOTS.size() and SNAPSHOTS[next_snap] <= tt + 0.001:
					snapshots[str(int(SNAPSHOTS[next_snap]))] = record.call(SNAPSHOTS[next_snap])
					next_snap += 1
			offline_cash += float(rep["cash_gained"])
			var d := int(start / 86400.0)
			# rewarded ad: double offline income (planned V0.5 reward)
			if int(day_ads.get(d, 0)) < int(sc["ads_per_day"]) and float(rep["cash_gained"]) > 0.0:
				sim.cash += float(rep["cash_gained"])
				ad_cash += float(rep["cash_gained"])
				day_ads[d] = int(day_ads.get(d, 0)) + 1
				ads_used += 1
			t = start
			bot.t = t
			while next_snap < SNAPSHOTS.size() and SNAPSHOTS[next_snap] <= t:
				snapshots[str(int(SNAPSHOTS[next_snap]))] = record.call(SNAPSHOTS[next_snap])
				next_snap += 1
			series.append(record.call(t))
		# online play
		var decide_acc := 999.0
		var boost_left := 0.0
		var d2 := int(start / 86400.0)
		var continuous: bool = sc.get("continuous", false)
		while t < end:
			var dt := 0.25 if t < 3600.0 else (1.0 if t < 86400.0 or not continuous else 10.0)
			dt = minf(dt, end - t)
			# remaining daily ads used as 2x production for 5 min (planned reward)
			if boost_left <= 0.0 and int(day_ads.get(d2, 0)) < int(sc["ads_per_day"]) and t > 60.0 and end - t >= 300.0:
				day_ads[d2] = int(day_ads.get(d2, 0)) + 1
				ads_used += 1
				boost_left = 300.0
				sim.prod_mult = 2.0
			if boost_left > 0.0:
				boost_left -= dt
				if boost_left <= 0.0:
					sim.prod_mult = 1.0
			var c0 := sim.cash
			sim.step(dt)
			if sim.prod_mult > 1.0:
				ad_cash += maxf(0.0, sim.cash - c0) * 0.5
			bot.taps(dt)
			t += dt
			bot.t = t
			decide_acc += dt
			var every := 2.0 if t < 7200.0 else (10.0 if not continuous or t < 86400.0 else 120.0)
			if decide_acc >= every:
				decide_acc = 0.0
				bot.decide()
			if sim.stats["sold_units"] > 0.0:
				bot.mark("first_sale")
			if t >= next_sample:
				series.append(record.call(t))
				next_sample = t + (sample_every if t < 3600.0 else (900.0 if t < 86400.0 else 21600.0))
			while next_snap < SNAPSHOTS.size() and SNAPSHOTS[next_snap] <= t:
				snapshots[str(int(SNAPSHOTS[next_snap]))] = record.call(SNAPSHOTS[next_snap])
				next_snap += 1
		sim.prod_mult = 1.0
	# trailing offline to horizon
	if t < horizon:
		var c3 := OfflineEngine.creditable_seconds(1.0, 1.0 + (horizon - t), econ)
		offline_cash += float(OfflineEngine.simulate(sim, float(c3["seconds"]), econ)["cash_gained"])
		t = horizon
	while next_snap < SNAPSHOTS.size():
		snapshots[str(int(SNAPSHOTS[next_snap]))] = record.call(SNAPSHOTS[next_snap])
		next_snap += 1
	series.append(record.call(t))
	var levels := {}
	for i in sim.station_count():
		levels[String(sim.sdef(i)["id"])] = int(sim.stations[i]["level"]) if sim.stations[i]["unlocked"] else 0
	return {
		"id": sc["id"], "ads_per_day": sc["ads_per_day"], "ads_used": ads_used,
		"ad_reward_cash": ad_cash, "offline_cash": offline_cash,
		"milestones": bot.milestones, "snapshots": snapshots, "series": series,
		"final": record.call(t), "final_levels": levels, "purchases": bot.purchases,
		"stuck_since": bot.stuck_since, "waiting_for": bot.waiting_for, "quests_done": quests.main_index,
	}
