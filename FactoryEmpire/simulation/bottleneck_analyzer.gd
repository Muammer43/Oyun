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

	# economics per final unit
	var sup: Dictionary = sim.sdef(0)
	var raw_res := String(sup["output"].keys()[0])
	var raw_per_final := 1.0 / (float(sup["output"][raw_res]) * float(conv.get(raw_res, 1.0)))
	var cost_per_final := raw_per_final * float(sup.get("unit_cost", 0.0))
	var price_final := float(sim.def["resources"][end_res].get("price", 0.0)) * sim.sales_mult
	var net_per_final := price_final - cost_per_final

	return {
		"throughput": throughput,             # final units / s
		"bottleneck": bottleneck,
		"capacities": caps,
		"manual": manual,
		"end_index": end_idx,
		"end_resource": end_res,
		"energy_factor": efactor,
		"energy_demand": demand,
		"energy_capacity": cap_kw,
		"net_per_final": net_per_final,
		"income_per_sec": throughput * net_per_final,
		"income_per_min": throughput * net_per_final * 60.0,
	}


## Predicted change of steady-state net income per minute for an action.
static func predict_delta_per_min(sim: FactorySim, overrides: Dictionary) -> float:
	var base := analyze(sim)
	var after := analyze(sim, overrides)
	return float(after["income_per_min"]) - float(base["income_per_min"])


static func predict_station_upgrade(sim: FactorySim, i: int, count: int = 1) -> float:
	return predict_delta_per_min(sim, {"level": {i: int(sim.stations[i]["level"]) + count}})


## Human-facing warnings derived from the live simulation and the analysis.
## Each warning: {"key": loc key, "station": index or -1, "severity": 0..2}
static func warnings(sim: FactorySim) -> Array:
	var out := []
	var a := analyze(sim)
	for i in a["manual"]:
		out.append({"key": "warn.worker_shortage", "station": i, "severity": 2})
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
