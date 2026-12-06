class_name FactorySim
extends RefCounted
## Factory Simulation Engine.
##
## A deterministic, render-independent model of one production chain:
##   supply -> process stations (linear chain) -> sales dock.
## Every unit sold has physically passed through every unlocked station:
## raw material is bought, stored in buffers with finite capacity, converted
## by machines with real input/output ratios and finally sold by the dock.
## Visuals only *read* this state. The engine is driven by fixed time steps
## from Game (see core/game.gd) so production is identical at any FPS.

const EPS := 0.000001

var def: Dictionary
var econ: Dictionary

var cash: float = 0.0
var stations: Array = []          # per-station runtime state (Dictionary)
var buffers: Dictionary = {}      # resource id -> amount (float)
var warehouse_levels: Dictionary = {"raw": 1, "wip": 1, "finished": 1}
var grid_level: int = 1
var time_played: float = 0.0

## External multipliers (research / prestige / boosts in later versions,
## offline efficiency right now). Kept explicit and multiplicative so their
## combination is well defined and auditable.
var prod_mult: float = 1.0
var sales_mult: float = 1.0

var energy_demand: float = 0.0
var energy_capacity: float = 0.0
var energy_factor: float = 1.0

var stats: Dictionary = {}
var events: Array = []            # drained by Game: {"type": ..., ...}

# rolling net income measurement (real simulation output, not an estimate)
var _win_acc_net: float = 0.0
var _win_acc_t: float = 0.0
var _win_samples: Array = []      # net cash per second samples
var income_per_sec: float = 0.0


func setup(factory_def: Dictionary, economy: Dictionary) -> void:
	def = factory_def
	econ = economy
	cash = float(econ.get("starting_cash", 0.0))
	stations.clear()
	for sdef in def["stations"]:
		stations.append({
			"level": 1,
			"unlocked": float(sdef.get("unlock_cost", 0.0)) <= 0.0,
			"automated": bool(sdef.get("starts_automated", false)),
			"charge": 0.0,
			"util": 0.0,
			"status": "ok",
		})
	buffers.clear()
	for r in def["resources"].keys():
		buffers[r] = 0.0
	warehouse_levels = {"raw": 1, "wip": 1, "finished": 1}
	grid_level = 1
	time_played = 0.0
	stats = {
		"produced": {},
		"sold_units": 0.0,
		"earned_total": 0.0,
		"raw_cost_total": 0.0,
		"spent_total": 0.0,
		"bottlenecks_resolved": 0,
		"taps": 0,
		"sold": {},
	}
	for r in def["resources"].keys():
		stats["produced"][r] = 0.0
		stats["sold"][r] = 0.0
	_update_energy()
	_validate_def()


func _validate_def() -> void:
	var st: Array = def["stations"]
	assert(st.size() >= 3, "factory needs supply, >=1 process, sales")
	assert(String(st[0]["type"]) == "supply", "first station must be supply")
	assert(String(st[st.size() - 1]["type"]) == "sales", "last station must be sales")


# ------------------------------------------------------------------ queries

func station_count() -> int:
	return stations.size()


func sdef(i: int) -> Dictionary:
	return def["stations"][i]


func dock_index() -> int:
	return stations.size() - 1


func is_process(i: int) -> bool:
	return String(sdef(i)["type"]) == "process"


## Index of the last unlocked process station: the end of the active chain.
func end_station_index() -> int:
	var idx := 1
	for i in range(1, stations.size() - 1):
		if stations[i]["unlocked"]:
			idx = i
		else:
			break
	return idx


## The product currently being sold (output of the last active station).
func end_resource() -> String:
	return String(sdef(end_station_index())["output"].keys()[0])


## First locked process station (stations unlock strictly in chain order).
func next_locked_index() -> int:
	for i in range(1, stations.size() - 1):
		if not stations[i]["unlocked"]:
			return i
	return -1


func station_inputs(i: int) -> Dictionary:
	if String(sdef(i)["type"]) == "sales":
		return {end_resource(): 1.0}
	return sdef(i).get("input", {})


func station_outputs(i: int) -> Dictionary:
	return sdef(i).get("output", {})


func resource_category(res: String) -> String:
	if res == end_resource():
		return "finished"
	return String(def["resources"][res].get("category", "wip"))


func capacity(res: String) -> float:
	return EconomyRules.warehouse_capacity(resource_category(res), int(warehouse_levels[resource_category(res)]), econ)


func price(res: String) -> float:
	return float(def["resources"][res].get("price", 0.0))


## Raw stock the supply keeps on hand: enough for `buffer_s` seconds of the
## first machine's maximum consumption, bounded by raw storage capacity.
func supply_target_stock() -> float:
	var sc: Dictionary = econ.get("supply", {})
	var raw := String(sdef(0)["output"].keys()[0])
	var need := 0.0
	var ins: Dictionary = sdef(1).get("input", {})
	if ins.has(raw):
		need = station_rate(1) * float(ins[raw])
	var target := maxf(float(sc.get("min_stock", 6.0)), need * float(sc.get("buffer_s", 10.0)))
	return minf(target, capacity(raw))


func station_rate(i: int, level_override: int = -1) -> float:
	var lv: int = int(stations[i]["level"]) if level_override < 0 else level_override
	return float(sdef(i)["base_rate"]) * EconomyRules.rate_mult(lv, econ) * prod_mult


func station_energy(i: int, level_override: int = -1) -> float:
	var lv: int = int(stations[i]["level"]) if level_override < 0 else level_override
	return EconomyRules.energy_kw(sdef(i), lv, econ)


func level_cap() -> int:
	return int(econ.get("level_cap", 100))


func upgrade_cost(i: int, count: int = 1) -> float:
	return EconomyRules.upgrade_cost_bulk(sdef(i), int(stations[i]["level"]), count)


func unlock_cost(i: int) -> float:
	return float(sdef(i).get("unlock_cost", 0.0))


func automation_cost(i: int) -> float:
	return float(sdef(i).get("automation_cost", 0.0))


func warehouse_upgrade_cost(cat: String) -> float:
	return EconomyRules.warehouse_cost(cat, int(warehouse_levels[cat]), econ)


func grid_upgrade_cost() -> float:
	return EconomyRules.grid_cost(grid_level, econ)


func factory_level() -> int:
	var total := 0
	for s in stations:
		if s["unlocked"]:
			total += int(s["level"])
	total += int(warehouse_levels["raw"]) + int(warehouse_levels["wip"]) + int(warehouse_levels["finished"]) + grid_level
	return int(total / 5)


# ------------------------------------------------------------------ actions
# All actions validate funds first: the balance can never become negative.

func _spend(amount: float) -> bool:
	if amount < 0.0 or cash + EPS < amount:
		return false
	cash = maxf(0.0, cash - amount)
	stats["spent_total"] = float(stats["spent_total"]) + amount
	return true


func can_upgrade(i: int, count: int = 1) -> bool:
	var s: Dictionary = stations[i]
	return s["unlocked"] and int(s["level"]) + count <= level_cap() and cash + EPS >= upgrade_cost(i, count)


func upgrade_station(i: int, count: int = 1) -> bool:
	if not can_upgrade(i, count):
		return false
	if not _spend(upgrade_cost(i, count)):
		return false
	var before := EconomyRules.tier_index(int(stations[i]["level"]), econ)
	stations[i]["level"] = int(stations[i]["level"]) + count
	var after := EconomyRules.tier_index(int(stations[i]["level"]), econ)
	_update_energy()
	events.append({"type": "machine_upgraded", "station": sdef(i)["id"], "level": stations[i]["level"], "tier_up": after > before})
	return true


func can_unlock(i: int) -> bool:
	return i == next_locked_index() and cash + EPS >= unlock_cost(i)


func unlock_station(i: int) -> bool:
	if not can_unlock(i):
		return false
	if not _spend(unlock_cost(i)):
		return false
	stations[i]["unlocked"] = true
	_update_energy()
	events.append({"type": "machine_purchased", "station": sdef(i)["id"]})
	return true


func can_automate(i: int) -> bool:
	var s: Dictionary = stations[i]
	return s["unlocked"] and not s["automated"] and cash + EPS >= automation_cost(i)


func automate_station(i: int) -> bool:
	if not can_automate(i):
		return false
	if not _spend(automation_cost(i)):
		return false
	stations[i]["automated"] = true
	events.append({"type": "automation_unlocked", "station": sdef(i)["id"]})
	return true


func warehouse_max_level() -> int:
	return int(econ["warehouse"].get("max_level", 50))


func can_upgrade_warehouse(cat: String) -> bool:
	return int(warehouse_levels[cat]) < warehouse_max_level() and cash + EPS >= warehouse_upgrade_cost(cat)


func upgrade_warehouse(cat: String) -> bool:
	if not can_upgrade_warehouse(cat):
		return false
	if not _spend(warehouse_upgrade_cost(cat)):
		return false
	warehouse_levels[cat] = int(warehouse_levels[cat]) + 1
	events.append({"type": "warehouse_upgraded", "category": cat, "level": warehouse_levels[cat]})
	return true


func can_upgrade_grid() -> bool:
	return grid_level < int(econ["grid"].get("max_level", 60)) and cash + EPS >= grid_upgrade_cost()


func upgrade_grid() -> bool:
	if not can_upgrade_grid():
		return false
	if not _spend(grid_upgrade_cost()):
		return false
	grid_level += 1
	_update_energy()
	events.append({"type": "grid_upgraded", "level": grid_level})
	return true


## Manual operation: a tap gives a non-automated station some working time.
func tap_station(i: int) -> bool:
	var s: Dictionary = stations[i]
	if not s["unlocked"] or s["automated"]:
		return false
	var m: Dictionary = econ.get("manual", {})
	s["charge"] = minf(float(m.get("max_charge", 8.0)), float(s["charge"]) + float(m.get("charge_per_tap", 2.5)))
	stats["taps"] = int(stats["taps"]) + 1
	if int(stats["taps"]) == 1:
		events.append({"type": "production_started", "station": sdef(i)["id"]})
	return true


# ---------------------------------------------------------------- simulation

func _update_energy() -> void:
	var demand := 0.0
	for i in stations.size():
		if stations[i]["unlocked"]:
			demand += station_energy(i)
	energy_demand = demand
	energy_capacity = EconomyRules.grid_capacity(grid_level, econ)
	# Shortage throttles every consumer proportionally instead of stopping
	# the factory outright.
	energy_factor = 1.0 if demand <= energy_capacity else energy_capacity / demand


## Advance the simulation by dt seconds.
##
## Flow step: rates are treated as constant during dt and material can move
## through the whole chain within one step, so the result does not depend on
## the step size (a long offline step gives the same flows as many short ones,
## see tests). Three passes over the linear chain:
##   1. forward  - potential cycles P[k]: own capacity, limited by the input
##                 buffer plus what the previous station can deliver this step;
##   2. dock     - sells the end product, then intermediate surplus above the
##                 reserve the next machine needs, downstream (= most valuable,
##                 checked by tests on all factory data) first, in one shared
##                 shipping capacity;
##   3. backward - actual cycles C[k]: limited by free output space plus what
##                 downstream consumes or the dock sells this step.
## BottleneckAnalyzer is the steady state of exactly this model.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	time_played += dt
	var end_idx := end_station_index()
	var dock := dock_index()
	for i in stations.size():
		var typ := String(sdef(i)["type"])
		if not stations[i]["unlocked"] or (typ == "process" and i > end_idx):
			stations[i]["util"] = 0.0
			stations[i]["status"] = "locked"
	var chain := []
	for k in range(0, end_idx + 1):
		chain.append(k)
	var n := chain.size()
	var capc := []      # max cycles this step
	var work := []
	var fac := []
	var res := []       # output resource of chain[k]
	var oq := []
	var iq := []        # input qty of chain[k] (k >= 1)
	for k in n:
		var d: Dictionary = sdef(k)
		var f := energy_factor if float(d.get("energy_kw", 0.0)) > 0.0 else 1.0
		var w := dt
		if not stations[k]["unlocked"]:
			w = 0.0
		elif not stations[k]["automated"]:
			w = minf(dt, float(stations[k]["charge"]))
		fac.append(f)
		work.append(w)
		capc.append(station_rate(k) * f * w)
		var o: Dictionary = d["output"]
		res.append(String(o.keys()[0]))
		oq.append(float(o.values()[0]))
		iq.append(0.0 if k == 0 else float(d["input"].values()[0]))
	var dd: Dictionary = sdef(dock)
	var dfac := energy_factor if float(dd.get("energy_kw", 0.0)) > 0.0 else 1.0
	var dwork := 0.0
	if stations[dock]["unlocked"]:
		dwork = dt if stations[dock]["automated"] else minf(dt, float(stations[dock]["charge"]))
	var dcap := station_rate(dock) * dfac * dwork

	# 1. forward: potential cycles
	var unit_cost := float(sdef(0).get("unit_cost", 0.0))
	var P := []
	P.resize(n)
	P[0] = float(capc[0])
	if unit_cost > 0.0:
		P[0] = minf(P[0], cash / unit_cost)
	for k in range(1, n):
		var avail: float = float(buffers[res[k - 1]]) + float(P[k - 1]) * float(oq[k - 1])
		P[k] = minf(float(capc[k]), avail / float(iq[k]))

	# 2 + 3. dock allocation and backward pass. Surplus selling is by price
	# (most valuable first); since what upstream can offer depends on what
	# downstream sells, the pass is repeated with the previous allocation as
	# the priority budget (converges in 1-2 rounds on short chains; the last
	# round is always feasible because it also caps by the budget left).
	var e := n - 1
	var s_end: float = maxf(0.0, minf(dcap, float(buffers[res[e]]) + float(P[e]) * float(oq[e])))
	var left0 := dcap - s_end
	var C := []
	C.resize(n)
	var sold := {}
	var prev := {}
	var reserve := [0.0]
	for k in range(1, e):
		reserve.append(surplus_reserve(k))
	var supply_target := supply_target_stock()
	for round in 3:
		sold = {res[e]: s_end}
		var left := left0
		C[e] = minf(float(P[e]), maxf(0.0, capacity(res[e]) - float(buffers[res[e]]) + s_end) / float(oq[e]))
		for k in range(e - 1, -1, -1):
			var cons: float = float(C[k + 1]) * float(iq[k + 1])
			var space: float
			var u := 0.0
			if k == 0:
				space = maxf(0.0, supply_target - float(buffers[res[0]]))
			else:
				space = maxf(0.0, capacity(res[k]) - float(buffers[res[k]]))
				var pk := price(res[k])
				var higher := 0.0
				for j in prev.keys():
					var pj2 := price(j)
					if j != res[k] and j != res[e] and (pj2 > pk or (pj2 == pk and res.find(j) > k)):
						higher += float(prev[j])
				var budget := minf(left, maxf(0.0, left0 - higher))
				var q: float = float(buffers[res[k]]) + float(P[k]) * float(oq[k]) - cons - float(reserve[k])
				u = clampf(q, 0.0, budget)
				left -= u
				sold[res[k]] = u
			C[k] = minf(float(P[k]), (space + cons + u) / float(oq[k]))
		if left > EPS:
			break   # shipping not saturated: every offer was fully sold, order is irrelevant
		var changed := false
		for r in sold.keys():
			if absf(float(sold[r]) - float(prev.get(r, 0.0))) > 0.000001 * (1.0 + float(sold[r])):
				changed = true
		prev = sold
		if not changed:
			break

	# apply
	var net := 0.0
	for k in n:
		var made: float = float(C[k]) * float(oq[k])
		var out_flow: float = float(sold.get(res[k], 0.0))
		if k < n - 1:
			out_flow += float(C[k + 1]) * float(iq[k + 1])
		buffers[res[k]] = clampf(float(buffers[res[k]]) + made - out_flow, 0.0, capacity(res[k]))
		stats["produced"][res[k]] = float(stats["produced"][res[k]]) + made
	var cost: float = float(C[0]) * unit_cost
	if cost > 0.0:
		cash = maxf(0.0, cash - cost)
		stats["raw_cost_total"] = float(stats["raw_cost_total"]) + cost
		net -= cost
	var revenue := 0.0
	var sold_total := 0.0
	for r in sold.keys():
		var q2: float = float(sold[r])
		if q2 <= 0.0:
			continue
		sold_total += q2
		revenue += q2 * price(r) * sales_mult
		stats["sold_units"] = float(stats["sold_units"]) + q2
		stats["sold"][r] = float(stats["sold"].get(r, 0.0)) + q2
	cash += revenue
	stats["earned_total"] = float(stats["earned_total"]) + revenue
	net += revenue

	# per-station bookkeeping (manual charge, utilisation, status)
	for k in n:
		_finish_station(k, float(C[k]), float(capc[k]), float(P[k]), float(work[k]), float(fac[k]), dt,
				"no_cash" if k == 0 else "starved", "ok" if k == 0 else "blocked")
	_finish_station(dock, sold_total, dcap, sold_total, dwork, dfac, dt, "starved", "starved")
	_track_income(net, dt)


func _finish_station(i: int, cycles: float, max_cycles: float, potential: float, work_time: float,
		factor: float, dt: float, low_input: String, low_output: String) -> void:
	var s: Dictionary = stations[i]
	if not s["unlocked"]:
		return
	if not s["automated"] and work_time <= EPS:
		s["util"] = 0.0
		s["status"] = "manual"
		return
	if not s["automated"] and max_cycles > EPS:
		s["charge"] = maxf(0.0, float(s["charge"]) - work_time * (cycles / max_cycles))
	var full := station_rate(i) * dt
	s["util"] = clampf(cycles / full, 0.0, 1.0) if full > EPS else 0.0
	if cycles >= max_cycles * 0.98:
		s["status"] = "low_power" if factor < 0.999 else "ok"
	elif potential < max_cycles * 0.98:
		s["status"] = low_input
	else:
		s["status"] = low_output

## Stock of station j's output kept for the next machine before the dock
## may sell the surplus: `reserve_s` seconds of the next machine's maximum
## consumption, at least `min_units`, at most `max_fraction` of storage.
func surplus_reserve(j: int) -> float:
	var sc: Dictionary = econ.get("surplus", {})
	var r := String(sdef(j)["output"].keys()[0])
	var need := 0.0
	var ins: Dictionary = sdef(j + 1).get("input", {})
	if ins.has(r):
		need = station_rate(j + 1) * float(ins[r])
	var target := maxf(float(sc.get("min_units", 5.0)), need * float(sc.get("reserve_s", 10.0)))
	return minf(target, capacity(r) * float(sc.get("max_fraction", 0.5)))


func _track_income(net: float, dt: float) -> void:
	_win_acc_net += net
	_win_acc_t += dt
	while _win_acc_t >= 1.0:
		# split the accumulated net proportionally into 1s samples
		var portion := _win_acc_net / _win_acc_t
		_win_samples.append(portion)
		_win_acc_net -= portion
		_win_acc_t -= 1.0
	var window := int(econ.get("income_window_s", 30))
	while _win_samples.size() > window:
		_win_samples.pop_front()
	if _win_samples.size() > 0:
		var sum := 0.0
		for v in _win_samples:
			sum += float(v)
		income_per_sec = sum / float(_win_samples.size())


func reset_income_window() -> void:
	_win_samples.clear()
	_win_acc_net = 0.0
	_win_acc_t = 0.0
	income_per_sec = 0.0


# ------------------------------------------------------------------ persistence

func to_dict() -> Dictionary:
	var st := []
	for s in stations:
		st.append({"level": s["level"], "unlocked": s["unlocked"], "automated": s["automated"], "charge": s["charge"]})
	return {
		"factory_id": def["id"],
		"cash": cash,
		"stations": st,
		"buffers": buffers.duplicate(),
		"warehouse_levels": warehouse_levels.duplicate(),
		"grid_level": grid_level,
		"time_played": time_played,
		"stats": stats.duplicate(true),
	}


## Restores saved state defensively: unknown/missing fields fall back to
## defaults, values are clamped into valid ranges.
func from_dict(d: Dictionary) -> void:
	cash = maxf(0.0, float(d.get("cash", cash)))
	var st: Array = d.get("stations", [])
	for i in mini(st.size(), stations.size()):
		var src: Dictionary = st[i]
		stations[i]["level"] = clampi(int(src.get("level", 1)), 1, level_cap())
		stations[i]["unlocked"] = bool(src.get("unlocked", stations[i]["unlocked"])) or unlock_cost(i) <= 0.0
		stations[i]["automated"] = bool(src.get("automated", stations[i]["automated"]))
		stations[i]["charge"] = clampf(float(src.get("charge", 0.0)), 0.0, 100.0)
	# enforce in-order unlocks
	var locked_seen := false
	for i in range(1, stations.size() - 1):
		if locked_seen:
			stations[i]["unlocked"] = false
		elif not stations[i]["unlocked"]:
			locked_seen = true
	var b: Dictionary = d.get("buffers", {})
	for r in buffers.keys():
		buffers[r] = maxf(0.0, float(b.get(r, 0.0)))
	var wl: Dictionary = d.get("warehouse_levels", {})
	for c in warehouse_levels.keys():
		warehouse_levels[c] = clampi(int(wl.get(c, 1)), 1, warehouse_max_level())
	grid_level = clampi(int(d.get("grid_level", 1)), 1, int(econ["grid"].get("max_level", 60)))
	time_played = maxf(0.0, float(d.get("time_played", 0.0)))
	var sd: Dictionary = d.get("stats", {})
	for k in stats.keys():
		if k == "produced" or k == "sold":
			var p: Dictionary = sd.get(k, {})
			for r in stats[k].keys():
				stats[k][r] = maxf(0.0, float(p.get(r, 0.0)))
		elif sd.has(k):
			stats[k] = sd[k]
	stats["bottlenecks_resolved"] = int(stats["bottlenecks_resolved"])
	stats["taps"] = int(stats["taps"])
	# clamp buffers into (possibly changed) capacities
	for r in buffers.keys():
		buffers[r] = minf(float(buffers[r]), capacity(r))
	_update_energy()
	reset_income_window()
