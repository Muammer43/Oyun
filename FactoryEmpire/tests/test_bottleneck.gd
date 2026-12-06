extends TestCase


func _prep(upto: int) -> FactorySim:
	var s := new_sim()
	s.cash = 1e9
	automate_all(s, upto)
	s.warehouse_levels = {"raw": 20, "wip": 20, "finished": 20}
	s.grid_level = 15
	s._update_energy()
	return s


func _measure_sold_rate(s: FactorySim, warm: float, window: float) -> float:
	run(s, warm)
	var res := s.end_resource()
	var u0: float = s.stats["sold"][res]
	run(s, window)
	return (float(s.stats["sold"][res]) - u0) / window


## Net cash income per second measured from the running simulation.
func _measure_income(s: FactorySim, warm: float, window: float) -> float:
	run(s, warm)
	var c0 := s.cash
	run(s, window)
	return (s.cash - c0) / window


func test_analytic_throughput_matches_simulation() -> void:
	for upto in [1, 2, 3, 5, 6]:
		var s := _prep(upto)
		for i in s.station_count():
			s.stations[i]["level"] = 1 + (i * 7) % 13
		s._update_energy()
		var a := BottleneckAnalyzer.analyze(s)
		var s2 := _prep(upto)
		for i in s2.station_count():
			s2.stations[i]["level"] = 1 + (i * 7) % 13
		s2._update_energy()
		var measured := _measure_sold_rate(s, 300.0, 300.0)
		check_rel(measured, float(a["throughput"]), 0.03, "end product rate, chain upto %d" % upto)
		var inc := _measure_income(s2, 300.0, 300.0)
		check_rel(inc, float(a["income_per_sec"]), 0.03, "net income, chain upto %d" % upto)


func test_identifies_bottleneck_station() -> void:
	var s := _prep(1)
	# saw 0.5*2=1 plank/s, supply 1.2 logs/s -> 2.4 planks/s, dock 1.5/s
	check_eq(int(BottleneckAnalyzer.analyze(s)["bottleneck"]), 1, "saw is bottleneck")
	s.stations[1]["level"] = 20
	s._update_energy()
	var b := int(BottleneckAnalyzer.analyze(s)["bottleneck"])
	check(b == 0 or b == s.dock_index(), "bottleneck moved away from saw")
	check_near(float(BottleneckAnalyzer.analyze(s)["capacities"][1]), s.station_rate(1) * 2.0 * s.energy_factor, 0.0001, "saw capacity in planks/s")


func test_bottleneck_considers_conversion_ratios() -> void:
	# Example from the design brief: raw 100, processing 80, packing 50, shipping 40
	# units/min -> the final output is limited by the smallest *converted* capacity.
	var s := _prep(3)  # supply, saw, planer, cnc, dock
	var a := BottleneckAnalyzer.analyze(s)
	var caps: Dictionary = a["capacities"]
	var mn := INF
	for k in caps.keys():
		mn = minf(mn, float(caps[k]))
	check_near(float(a["chain_capacity"]), mn, 0.000001, "chain capacity = min converted capacity")
	check(float(a["throughput"]) <= float(a["chain_capacity"]) + 0.000001, "end output never above chain capacity")
	# supply: 1.2 logs/s * (2 planks * 1 * 1/2) = 1.2 parts/s
	check_near(float(caps[0]), 1.2 * s.prod_mult * 1.0, 0.0001, "supply converted to final units")


func test_manual_station_reported_as_worker_shortage() -> void:
	var s := new_sim()
	var a := BottleneckAnalyzer.analyze(s)
	check(a["manual"].has(1), "saw manual")
	check(a["manual"].has(s.dock_index()), "dock manual")
	check_near(float(a["throughput"]), 0.0, 0.0000001)
	check_near(float(a["income_per_sec"]), 0.0, 0.0000001, "manual line earns nothing")
	var w := BottleneckAnalyzer.warnings(s)
	var keys := w.map(func(x): return x["key"])
	check(keys.has("warn.worker_shortage"), "worker shortage warning")


func test_warnings_power_and_storage() -> void:
	var s := new_sim()
	s.cash = 1e9
	automate_all(s, 1)
	s.stations[s.dock_index()]["automated"] = false
	s.stations[1]["level"] = 100
	s._update_energy()
	run(s, 200.0)
	var keys := BottleneckAnalyzer.warnings(s).map(func(x): return x["key"])
	check(keys.has("warn.low_power"), "low power warning")
	check(keys.has("warn.storage_full_finished"), "finished storage full warning: %s" % str(keys))


func _prep_unique() -> FactorySim:
	var s := _prep(2)
	s.stations[2]["level"] = 3   # planer has spare capacity -> saw is the unique bottleneck
	s._update_energy()
	return s


func test_upgrade_prediction_matches_simulation() -> void:
	var s := _prep_unique()
	var a := BottleneckAnalyzer.analyze(s)
	var b := int(a["bottleneck"])
	var predicted := BottleneckAnalyzer.predict_station_upgrade(s, b, 1)
	check(predicted > 0.0, "upgrading the bottleneck helps")
	# non-bottleneck with spare capacity: no predicted gain
	var other := -1
	for i in a["capacities"].keys():
		if int(i) != b and float(a["capacities"][i]) > float(a["throughput"]) * 1.5:
			other = int(i)
	if other >= 0:
		check_near(BottleneckAnalyzer.predict_station_upgrade(s, other, 1), 0.0, 0.000001, "non-bottleneck gives 0")
	# verify against two real simulations
	var base := _prep_unique()
	var up := _prep_unique()
	up.stations[b]["level"] = int(up.stations[b]["level"]) + 1
	up._update_energy()
	var r0 := _measure_income(base, 300.0, 300.0)
	var r1 := _measure_income(up, 300.0, 300.0)
	var sim_delta_per_min := (r1 - r0) * 60.0
	check_rel(sim_delta_per_min, predicted, 0.08, "predicted delta vs simulated delta")


func test_unlock_prediction_increases_income() -> void:
	var s := _prep(1)
	var d := BottleneckAnalyzer.predict_delta_per_min(s, {"unlock": 2, "automate": 2})
	check(d > 0.0, "planer raises income per minute: %f" % d)


func test_tied_bottlenecks_group_prediction() -> void:
	var s := _prep(3)   # saw, planer, cnc all 0.5 parts/s at level 1
	var a := BottleneckAnalyzer.analyze(s)
	check(a["bottleneck_group"].size() >= 2, "tie detected: %s" % str(a["bottleneck_group"]))
	var g := BottleneckAnalyzer.predict_group_upgrade(s)
	check(float(g["gain"]) > 0.0, "group upgrade gains")
	var cost := 0.0
	for i in g["stations"]:
		cost += s.upgrade_cost(int(i))
	check_near(float(g["cost"]), cost, 0.0001, "group cost")


func test_new_machine_is_additive() -> void:
	# Unlocking a level-1 machine behind a strong line must not reduce income:
	# what it cannot process yet is sold as surplus.
	var s := _prep(2)
	for i in s.station_count():
		s.stations[i]["level"] = 30
	s.stations[3]["level"] = 1   # the newly built CNC starts at level 1
	s._update_energy()
	var before := BottleneckAnalyzer.analyze(s)
	var after := BottleneckAnalyzer.analyze(s, {"unlock": 3, "automate": 3})
	check(float(after["income_per_sec"]) >= float(before["income_per_sec"]), "unlock never lowers income")
	check(float(after["sold"].get("planed_plank", 0.0)) > 0.0, "surplus planed planks are sold")
	# and the simulation agrees
	s.stations[3]["unlocked"] = true
	s.stations[3]["automated"] = true
	s._update_energy()
	check_rel(_measure_income(s, 300.0, 300.0), float(after["income_per_sec"]), 0.03, "sim income with surplus sales")


func test_dock_saturation_backs_up_line() -> void:
	var s := _prep(2)
	s.warehouse_levels = {"raw": 3, "wip": 3, "finished": 3}   # realistic stores: fill quickly
	s.stations[0]["level"] = 40
	s.stations[1]["level"] = 40
	s._update_energy()
	var a := BottleneckAnalyzer.analyze(s)
	check_near(float(a["dock_used"]), float(a["dock_capacity"]), 0.0001, "dock saturated")
	check_rel(_measure_income(s, 300.0, 300.0), float(a["income_per_sec"]), 0.03, "income with saturated dock")


func test_energy_wall_bundle_prediction() -> void:
	var s := _prep(3)
	s.stations[3]["level"] = 10
	# grid exactly at the edge: demand fits now, any upgrade overloads it
	s.grid_level = 1
	while EconomyRules.grid_capacity(s.grid_level, s.econ) < s.energy_demand:
		s.grid_level += 1
	s._update_energy()
	var plain := BottleneckAnalyzer.predict_station_upgrade(s, 3)
	var wp := BottleneckAnalyzer.predict_upgrade_with_power(s, 3)
	if s.energy_demand - s.station_energy(3) + s.station_energy(3, 11) > s.energy_capacity:
		check(int(wp["grid_levels"]) >= 1, "bundle adds grid levels")
		check(float(wp["gain"]) > plain, "bundle better than plain upgrade under energy wall")
	check(float(wp["gain"]) > 0.0, "bundle gain positive")
