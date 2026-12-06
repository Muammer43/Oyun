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
	var u0: float = s.stats["sold_units"]
	run(s, window)
	return (float(s.stats["sold_units"]) - u0) / window


func test_analytic_throughput_matches_simulation() -> void:
	for upto in [1, 2, 3, 5, 6]:
		var s := _prep(upto)
		for i in s.station_count():
			s.stations[i]["level"] = 1 + (i * 7) % 13
		s._update_energy()
		var a := BottleneckAnalyzer.analyze(s)
		var measured := _measure_sold_rate(s, 300.0, 300.0)
		check_rel(measured, float(a["throughput"]), 0.03, "chain upto %d" % upto)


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
	check_near(float(a["throughput"]), mn, 0.000001, "throughput = min converted capacity")
	# supply: 1.2 logs/s * (2 planks * 1 * 1/2) = 1.2 parts/s
	check_near(float(caps[0]), 1.2 * s.prod_mult * 1.0, 0.0001, "supply converted to final units")


func test_manual_station_reported_as_worker_shortage() -> void:
	var s := new_sim()
	var a := BottleneckAnalyzer.analyze(s)
	check(a["manual"].has(1), "saw manual")
	check(a["manual"].has(s.dock_index()), "dock manual")
	check_near(float(a["throughput"]), 0.0, 0.0000001)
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
	var r0 := _measure_sold_rate(base, 300.0, 300.0)
	var r1 := _measure_sold_rate(up, 300.0, 300.0)
	var sim_delta_per_min := (r1 - r0) * float(a["net_per_final"]) * 60.0
	check_rel(sim_delta_per_min, predicted, 0.08, "predicted delta vs simulated delta")


func test_unlock_prediction_increases_income() -> void:
	var s := _prep(1)
	var d := BottleneckAnalyzer.predict_delta_per_min(s, {"unlock": 2, "automate": 2})
	check(d > 0.0, "planer raises income per minute: %f" % d)
