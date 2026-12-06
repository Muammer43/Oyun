class_name BottleneckAnalyzer
extends RefCounted
## Smart production bottleneck system.
##
## Computes the steady-state capacity of every station of the active chain,
## expressed in *final product units per second* (taking every input/output
## conversion ratio downstream into account), using exactly the same rate,
## energy and level formulas as FactorySim. The chain throughput is the
## minimum of those capacities; the arg-min is the bottleneck.
##
## "What-if" overrides let the UI show the real effect of an upgrade before
## buying it (e.g. level +1, grid +1, automate, unlock next station).
## tests/test_bottleneck.gd verifies these predictions against long runs of
## the actual simulation.


## overrides keys (all optional):
##   "level": {station_index: new_level}
##   "automate": station_index
##   "unlock": station_index
##   "grid_level": int
##   "assume_automated": bool  -> treat manual stations as automated
static func analyze(sim: FactorySim, overrides: Dictionary = {}) -> Dictionary:
	var n := sim.station_count()
	var levels := []
	var unlocked := []
	var automated := []
	for i in n:
		levels.append(int(sim.stations[i]["level"]))
		unlocked.append(bool(sim.stations[i]["unlocked"]))
		automated.append(bool(sim.stations[i]["automated"]))
	var lv_over: Dictionary = overrides.get("level", {})
	for k in lv_over.keys():
		levels[int(k)] = int(lv_over[k])
	if overrides.has("automate"):
		automated[int(overrides["automate"])] = true
	if overrides.has("unlock"):
		unlocked[int(overrides["unlock"])] = true
	var assume_auto: bool = overrides.get("assume_automated", false)
	var grid_lv: int = int(overrides.get("grid_level", sim.grid_level))

	# energy factor under these assumptions
	var demand := 0.0
	for i in n:
		if unlocked[i]:
			demand += EconomyRules.energy_kw(sim.sdef(i), levels[i], sim.econ)
	var cap_kw := EconomyRules.grid_capacity(grid_lv, sim.econ)
	var efactor := 1.0 if demand <= cap_kw else cap_kw / demand

	# active chain end
	var end_idx := 1
	for i in range(1, n - 1):
		if unlocked[i]:
			end_idx = i
		else:
			break
	var end_res := String(sim.sdef(end_idx)["output"].keys()[0])

	# conv[r] = final units obtainable from one unit of resource r
	var conv := {end_res: 1.0}
	for i in range(end_idx, 0, -1):
		var d: Dictionary = sim.sdef(i)
		var in_res := String(d["input"].keys()[0])
		var in_qty := float(d["input"][in_res])
		var out_res := String(d["output"].keys()[0])
		var out_qty := float(d["output"][out_res])
		conv[in_res] = out_qty / in_qty * float(conv[out_res])

	var chain := [0]
	for i in range(1, end_idx + 1):
		chain.append(i)
	chain.append(n - 1)

	var caps := {}          # station index -> final units / s
	var manual := []
	var throughput := INF
	var bottleneck := -1
	for i in chain:
		var d: Dictionary = sim.sdef(i)
		var rate: float = float(d["base_rate"]) * EconomyRules.rate_mult(levels[i], sim.econ) * sim.prod_mult
		if float(d.get("energy_kw", 0.0)) > 0.0:
			rate *= efactor
		var fpc := 1.0  # final units per cycle
		match String(d["type"]):
			"supply":
				var r0 := String(d["output"].keys()[0])
				fpc = float(d["output"][r0]) * float(conv.get(r0, 0.0))
			"process":
				var r1 := String(d["output"].keys()[0])
				fpc = float(d["output"][r1]) * float(conv[r1])
			"sales":
				fpc = 1.0
		var c := rate * fpc
		if not automated[i] and not assume_auto:
			manual.append(i)
			c = 0.0
		caps[i] = c
		if c < throughput:
			throughput = c
			bottleneck = i

	# all stations sharing the minimum capacity (ties are common when
	# machines are upgraded evenly; a single upgrade then gains nothing)
	var group := []
	if throughput < INF:
		for i in chain:
			if float(caps[i]) <= throughput * (1.0 + 0.000001) + 0.0000001:
				group.append(i)

	# ---- steady-state flow model (mirrors the flow step in FactorySim.step) ----
	# cycles per second each station can actually run, given its inputs
	var cyc := {}
	for i in chain:
		var d2: Dictionary = sim.sdef(i)
		var r2: float = float(d2["base_rate"]) * EconomyRules.rate_mult(levels[i], sim.econ) * sim.prod_mult
		if float(d2.get("energy_kw", 0.0)) > 0.0:
			r2 *= efactor
		if not automated[i] and not assume_auto:
			r2 = 0.0
		cyc[i] = r2
	var sup: Dictionary = sim.sdef(0)
	var raw_res := String(sup["output"].keys()[0])
	var avail: float = float(cyc[0]) * float(sup["output"][raw_res])   # raw units/s
	var run := {}        # station -> cycles/s actually run
	var flow := {}       # station -> output units/s
	var offered := {}    # resource -> units/s offered to the dock
	var prev_flow := 0.0
	for j in range(1, end_idx + 1):
		var dj: Dictionary = sim.sdef(j)
		var in_q := float(dj["input"].values()[0])
		var out_q := float(dj["output"].values()[0])
		var c: float = minf(float(cyc[j]), avail / in_q)
		run[j] = c
		flow[j] = c * out_q
		if j > 1:
			var prev_res := String(sim.sdef(j - 1)["output"].keys()[0])
			offered[prev_res] = maxf(0.0, prev_flow - c * in_q)
		avail = flow[j]
		prev_flow = flow[j]
	offered[end_res] = float(flow[end_idx])
	# dock: most valuable first, shared capacity
	var dock_cap: float = float(cyc[n - 1])
	var order: Array = offered.keys()
	order.sort_custom(func(x, y): return float(sim.def["resources"][x].get("price", 0.0)) > float(sim.def["resources"][y].get("price", 0.0)))
	var sold := {}
	var left := dock_cap
	for r in order:
		var q: float = minf(left, float(offered[r]))
		sold[r] = q
		left -= q
	# unsold output backs up the line: upstream stations slow down accordingly
	var carry := 0.0
	for k in range(end_idx, 0, -1):
		var dk: Dictionary = sim.sdef(k)
		var rk := String(dk["output"].keys()[0])
		var unsold: float = float(offered.get(rk, 0.0)) - float(sold.get(rk, 0.0)) + carry
		var red: float = minf(float(run[k]), unsold / float(dk["output"].values()[0]))
		run[k] = float(run[k]) - red
		carry = red * float(dk["input"].values()[0])
	var raw_used: float = float(run.get(1, 0.0)) * float(sim.sdef(1)["input"].values()[0])
	var cost: float = raw_used / float(sup["output"][raw_res]) * float(sup.get("unit_cost", 0.0))
	var revenue := 0.0
	for r in sold.keys():
		revenue += float(sold[r]) * float(sim.def["resources"][r].get("price", 0.0)) * sim.sales_mult
	var income := revenue - cost
	var end_sold: float = float(sold.get(end_res, 0.0))

	return {
		"throughput": end_sold,               # end product units sold / s
		"chain_capacity": throughput,         # min converted capacity (end units / s)
		"bottleneck": bottleneck,
		"bottleneck_group": group,
		"capacities": caps,
		"manual": manual,
		"end_index": end_idx,
		"end_resource": end_res,
		"energy_factor": efactor,
		"energy_demand": demand,
		"energy_capacity": cap_kw,
		"sold": sold,
		"dock_capacity": dock_cap,
		"dock_used": dock_cap - left,
		"raw_per_sec": raw_used,
		"revenue_per_sec": revenue,
		"cost_per_sec": cost,
		"income_per_sec": income,
		"income_per_min": income * 60.0,
	}


## Predicted change of steady-state net income per minute for an action.
static func predict_delta_per_min(sim: FactorySim, overrides: Dictionary) -> float:
	var base := analyze(sim)
	var after := analyze(sim, overrides)
	return float(after["income_per_min"]) - float(base["income_per_min"])


static func predict_station_upgrade(sim: FactorySim, i: int, count: int = 1) -> float:
	return predict_delta_per_min(sim, {"level": {i: int(sim.stations[i]["level"]) + count}})


## Any what-if (see analyze overrides) bundled with the grid levels needed
## to keep energy demand covered. Returns {"gain", "grid_levels", "grid_cost"}.
static func predict_with_power(sim: FactorySim, overrides: Dictionary) -> Dictionary:
	var demand := 0.0
	var lv_over: Dictionary = overrides.get("level", {})
	for i in sim.station_count():
		var unl: bool = sim.stations[i]["unlocked"] or int(overrides.get("unlock", -1)) == i
		if unl:
			demand += sim.station_energy(i, int(lv_over.get(i, -1)))
	var g := sim.grid_level
	var cost := 0.0
	var gmax := int(sim.econ["grid"].get("max_level", 60))
	while EconomyRules.grid_capacity(g, sim.econ) < demand and g < gmax:
		cost += EconomyRules.grid_cost(g, sim.econ)
		g += 1
	var ov := overrides.duplicate(true)
	ov["grid_level"] = g
	return {"gain": predict_delta_per_min(sim, ov), "grid_levels": g - sim.grid_level, "grid_cost": cost}


## Station upgrade bundled with the power-grid levels it needs so energy
## demand stays covered. Returns {"gain", "grid_levels", "grid_cost"}.
## Used when a plain upgrade would overload the grid (negative effect).
static func predict_upgrade_with_power(sim: FactorySim, i: int) -> Dictionary:
	return predict_with_power(sim, {"level": {i: int(sim.stations[i]["level"]) + 1}})


## Upgrading every station of a tied bottleneck group by one level.
## Returns {"gain": income/min delta, "cost": total cash, "stations": [...]}.
static func predict_group_upgrade(sim: FactorySim) -> Dictionary:
	var a := analyze(sim)
	var group: Array = a["bottleneck_group"]
	var lv := {}
	var cost := 0.0
	for i in group:
		if int(sim.stations[i]["level"]) >= sim.level_cap():
			return {"gain": 0.0, "cost": 0.0, "stations": group}
		lv[i] = int(sim.stations[i]["level"]) + 1
		cost += sim.upgrade_cost(i)
	var after := analyze(sim, {"level": lv})
	return {"gain": float(after["income_per_min"]) - float(a["income_per_min"]), "cost": cost, "stations": group}


## Human-facing warnings derived from the live simulation and the analysis.
## Each warning: {"key": loc key, "station": index or -1, "severity": 0..2}
static func warnings(sim: FactorySim) -> Array:
	var out := []
	var a := analyze(sim)
	for i in a["manual"]:
		out.append({"key": "warn.worker_shortage", "station": i, "severity": 1})
	if sim.energy_factor < 0.999:
		out.append({"key": "warn.low_power", "station": -1, "severity": 2})
	var seen_full := {}
	for i in sim.station_count():
		var st := String(sim.stations[i]["status"])
		if st == "blocked" and String(sim.sdef(i)["type"]) != "supply":
			# a full raw-material store just means supply is ahead of demand
			for r in sim.station_outputs(i):
				var cat := sim.resource_category(r)
				if not seen_full.has(cat):
					seen_full[cat] = true
					out.append({"key": "warn.storage_full_" + cat, "station": i, "severity": 1})
		elif st == "no_cash":
			out.append({"key": "warn.no_cash", "station": i, "severity": 1})
	var b := int(a["bottleneck"])
	if b >= 0 and a["manual"].is_empty():
		var d: Dictionary = sim.sdef(b)
		var key := "warn.machine_shortage"
		match String(d["type"]):
			"supply":
				key = "warn.raw_shortage"
			"sales":
				key = "warn.shipping_shortage"
			_:
				if String(d.get("visual", "")) == "packer":
					key = "warn.packaging_delay"
		out.append({"key": key, "station": b, "severity": 0})
	return out
