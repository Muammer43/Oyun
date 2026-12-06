extends TestCase


func test_clock_protection() -> void:
	var e := econ()
	var c := OfflineEngine.creditable_seconds(1000.0, 4600.0, e)
	check_near(float(c["seconds"]), 3600.0, 0.001, "normal 1h")
	check(not c["suspicious"])
	c = OfflineEngine.creditable_seconds(100000.0, 1000.0, e)
	check_near(float(c["seconds"]), 0.0, 0.001, "rollback gives nothing")
	check(c["suspicious"], "rollback flagged")
	c = OfflineEngine.creditable_seconds(1000.0, 1000.0 + 3600.0 * 48.0, e)
	check_near(float(c["seconds"]), 8.0 * 3600.0, 0.001, "capped at 8h")
	check(c["capped"])
	c = OfflineEngine.creditable_seconds(0.0, 1000.0, e)
	check_near(float(c["seconds"]), 0.0, 0.001, "no previous save")
	c = OfflineEngine.creditable_seconds(1000.0, 1000.0 + 3600.0 * 48.0, e, 4.0)
	check_near(float(c["seconds"]), 12.0 * 3600.0, 0.001, "research bonus hours extend cap")


func test_offline_income_uses_real_capacity_at_60_percent() -> void:
	var s := new_sim()
	s.cash = 1e6
	automate_all(s, 2)
	s.warehouse_levels = {"raw": 25, "wip": 25, "finished": 25}
	s.grid_level = 10
	s._update_energy()
	var a := BottleneckAnalyzer.analyze(s)
	var logs0: float = s.buffers["log"]
	var rep := OfflineEngine.simulate(s, 3600.0, econ())
	var expected := float(a["income_per_sec"]) * 0.6 * 3600.0
	# raw stock bought ahead of consumption is inventory (an asset), not a loss
	var inventory := (float(s.buffers["log"]) - logs0) * 1.0
	check_rel(float(rep["cash_gained"]) + inventory, expected, 0.03, "offline 1h income (cash + raw inventory)")
	check_near(s.prod_mult, 1.0, 0.0000001, "multiplier restored")


func test_offline_respects_storage_and_manual() -> void:
	var s := new_sim()
	s.cash = 100.0
	s.tap_station(1)
	var rep := OfflineEngine.simulate(s, 3600.0, econ())
	check_near(float(rep["cash_gained"]), 0.0, 0.0001, "manual factory earns nothing offline")
	check_near(float(s.stations[1]["charge"]), 0.0, 0.0001, "tap charge not carried")
	# automated saw but manual dock: storage fills, nothing sold
	s.automate_station(1)
	rep = OfflineEngine.simulate(s, 3600.0, econ())
	check_near(float(rep["units_sold"]), 0.0, 0.0001, "no sales without shipping")
	check(float(s.buffers["plank"]) <= s.capacity("plank") + 0.0001, "storage limit respected")


func test_offline_8h_performance() -> void:
	var s := new_sim()
	s.cash = 1e9
	automate_all(s)
	s.grid_level = 30
	s._update_energy()
	var t0 := Time.get_ticks_msec()
	OfflineEngine.simulate(s, 8.0 * 3600.0, econ())
	var ms := Time.get_ticks_msec() - t0
	print("      offline 8h simulation: %d ms" % ms)
	check(ms < 2000, "8h offline replay under 2s (%d ms)" % ms)


## Regression for the coarse-step bug: 8 h offline at late-game machine levels
## with level-1 storage must credit the full 60 % of steady-state income.
func test_offline_late_game_small_storage() -> void:
	var s := new_sim()
	s.cash = 1e6
	automate_all(s)
	for i in s.station_count():
		s.stations[i]["level"] = 70
	s.grid_level = 40
	s._update_energy()
	run(s, 120.0)
	var a := BottleneckAnalyzer.analyze(s)
	var rep := OfflineEngine.simulate(s, 8.0 * 3600.0, econ())
	check_rel(float(rep["cash_gained"]), float(a["income_per_sec"]) * 0.6 * 8.0 * 3600.0, 0.02, "8h late-game offline credit")
