extends TestCase


func _big_storage(s: FactorySim) -> void:
	s.warehouse_levels = {"raw": 30, "wip": 30, "finished": 30}


func test_initial_state() -> void:
	var s := new_sim()
	check_eq(s.end_resource(), "plank", "starts selling planks")
	check(s.stations[0]["automated"], "supply automated")
	check(not s.stations[1]["automated"], "saw manual at start")
	check(not s.stations[2]["unlocked"], "planer locked")
	check_eq(s.next_locked_index(), 2)


func test_raw_material_consumption_and_conservation() -> void:
	var s := new_sim()
	s.cash = 1000.0
	automate_all(s, 1)
	_big_storage(s)
	run(s, 60.0)
	var logs_bought: float = s.stats["raw_cost_total"] / 1.0
	check_near(float(s.stats["produced"]["log"]), logs_bought, 0.001, "logs produced == logs paid")
	var logs_consumed: float = float(s.stats["produced"]["log"]) - float(s.buffers["log"])
	check_near(float(s.stats["produced"]["plank"]), logs_consumed * 2.0, 0.001, "1 log -> 2 planks")
	check_near(float(s.stats["sold_units"]) + float(s.buffers["plank"]), float(s.stats["produced"]["plank"]), 0.001, "planks sold + stored == produced")
	check_near(float(s.stats["earned_total"]), float(s.stats["sold_units"]) * 1.5, 0.001, "revenue = units * price")


func test_machine_capacity_limit() -> void:
	var s := new_sim()
	s.cash = 1000.0
	automate_all(s, 1)
	_big_storage(s)
	run(s, 100.0)
	# saw: 0.5 cycles/s * 2 planks = 1 plank/s max
	var planks: float = s.stats["produced"]["plank"]
	check(planks <= 100.0 + 0.001, "never exceeds capacity: %f" % planks)
	check(planks >= 95.0, "runs near capacity: %f" % planks)


func test_storage_full_blocks_line() -> void:
	var s := new_sim()
	s.cash = 1000.0
	s.stations[1]["automated"] = true   # saw automatic, dock stays manual and idle
	run(s, 300.0)
	var cap := s.capacity("plank")
	check_near(float(s.buffers["plank"]), cap, 0.001, "finished storage filled to capacity")
	check_eq(String(s.stations[1]["status"]), "blocked", "saw blocked")
	check(float(s.buffers["log"]) <= s.capacity("log") + 0.0001, "raw within capacity")
	check(float(s.buffers["log"]) <= s.supply_target_stock() + 0.0001, "supply does not overbuy")
	check_near(float(s.stats["raw_cost_total"]), float(s.stats["produced"]["log"]), 0.0001, "only purchased logs paid")
	check_eq(String(s.stations[s.dock_index()]["status"]), "manual", "dock waiting for operator")


func test_energy_shortage_throttles_not_stops() -> void:
	var s := new_sim()
	s.cash = 1e9
	automate_all(s, 1)
	_big_storage(s)
	s.stations[1]["level"] = 100
	s.stations[0]["level"] = 100
	s.stations[s.dock_index()]["level"] = 100
	s._update_energy()
	check(s.energy_factor < 1.0 and s.energy_factor > 0.0, "factor in (0,1): %f" % s.energy_factor)
	run(s, 20.0)
	var expected := s.station_rate(1) * s.energy_factor * 2.0 * 20.0
	var planks: float = s.stats["produced"]["plank"]
	check(planks > 0.0, "still producing")
	check(planks <= expected * 1.001, "throttled by energy")
	check(planks >= expected * 0.9, "close to throttled capacity")
	check_eq(String(s.stations[1]["status"]), "low_power")
	s.grid_level = 20
	s._update_energy()
	check_near(s.energy_factor, 1.0, 0.000001, "grid upgrade fixes power")


func test_no_cash_stops_raw_purchase_safely() -> void:
	var s := new_sim()
	s.cash = 0.0
	automate_all(s, 1)
	run(s, 5.0)
	check_near(float(s.stats["produced"]["log"]), 0.0, 0.000001, "no logs without cash")
	check_eq(String(s.stations[0]["status"]), "no_cash")
	check(s.cash >= 0.0)


func test_manual_station_needs_taps() -> void:
	var s := new_sim()
	s.cash = 100.0
	run(s, 10.0)
	check_near(float(s.stats["produced"]["plank"]), 0.0, 0.000001, "manual saw idle without taps")
	check_eq(String(s.stations[1]["status"]), "manual")
	check(s.tap_station(1), "tap accepted")
	run(s, 10.0)
	# 2.5s of work at 0.5 cycles/s * 2 planks = 2.5 planks
	check_near(float(s.stats["produced"]["plank"]), 2.5, 0.05, "one tap = 2.5s of work")
	check(not s.tap_station(0), "automated station ignores taps")


func test_automation_runs_continuously() -> void:
	var s := new_sim()
	s.cash = 100.0
	check(s.automate_station(1), "automate saw")
	check(s.automate_station(s.dock_index()), "automate dock")
	run(s, 60.0)
	check(float(s.stats["sold_units"]) > 40.0, "sold without taps: %f" % float(s.stats["sold_units"]))
	check(s.cash > 100.0 - 12.0 - 25.0, "profitable")


func test_full_wood_chain_conversion() -> void:
	var s := new_sim()
	s.cash = 1e6
	automate_all(s)
	_big_storage(s)
	for i in s.station_count():
		s.stations[i]["level"] = 30
	s.grid_level = 30
	s._update_energy()
	check_eq(s.end_resource(), "packed_furniture")
	run(s, 300.0)
	var logs_consumed: float = float(s.stats["produced"]["log"]) - float(s.buffers["log"])
	# 1 log -> 2 plank -> 2 planed -> 1 part -> 0.5 raw furn -> 0.5 furn -> 0.5 packed
	var final_equiv: float = float(s.stats["produced"]["packed_furniture"]) \
		+ float(s.stats["sold"]["plank"]) * 0.25 + float(s.stats["sold"]["planed_plank"]) * 0.25 \
		+ float(s.stats["sold"]["furniture_part"]) * 0.5 + float(s.stats["sold"]["raw_furniture"]) + float(s.stats["sold"]["furniture"])
	var wip_equiv: float = float(s.buffers["plank"]) * 0.25 + float(s.buffers["planed_plank"]) * 0.25 \
		+ float(s.buffers["furniture_part"]) * 0.5 + float(s.buffers["raw_furniture"]) + float(s.buffers["furniture"])
	check_rel(final_equiv + wip_equiv, logs_consumed * 0.5, 0.001, "mass balance across 6 stages")
	check(float(s.stats["sold_units"]) > 0.0, "final products sold")


func test_fps_independence() -> void:
	var a := new_sim()
	var b := new_sim()
	for s in [a, b]:
		s.cash = 1000.0
		automate_all(s, 2)
		_big_storage(s)
	run(a, 120.0, 0.1)
	run(b, 120.0, 1.0 / 60.0)
	check_rel(float(b.stats["sold_units"]), float(a.stats["sold_units"]), 0.02, "same output at 10Hz and 60Hz")
	var c := new_sim()
	c.cash = 1000.0
	automate_all(c, 2)
	_big_storage(c)
	run(c, 120.0, 0.1)
	check_eq(c.stats["sold_units"], a.stats["sold_units"], "deterministic")


func test_other_factories_run_on_same_engine() -> void:
	for id in ["metal_works", "food_plant"]:
		var s := new_sim(id)
		s.cash = 1e7
		automate_all(s)
		s.grid_level = 10
		s.warehouse_levels = {"raw": 10, "wip": 10, "finished": 10}
		s._update_energy()
		run(s, 120.0)
		check(float(s.stats["sold_units"]) > 0.0, id + " sells")
		check(s.stats["earned_total"] > s.stats["raw_cost_total"], id + " profitable when automated")


func test_save_roundtrip_of_sim() -> void:
	var s := new_sim()
	s.cash = 5000.0
	s.automate_station(1)
	s.unlock_station(2)
	s.upgrade_station(1, 3)
	run(s, 30.0)
	var d := s.to_dict()
	var t := new_sim()
	t.from_dict(JSON.parse_string(JSON.stringify(d)))
	check_near(t.cash, s.cash, 0.0001, "cash")
	check_eq(int(t.stations[1]["level"]), int(s.stations[1]["level"]), "level")
	check_eq(t.stations[2]["unlocked"], true, "unlocked")
	check_eq(t.end_resource(), s.end_resource(), "end resource")
	check_near(float(t.buffers["plank"]), float(s.buffers["plank"]), 0.0001, "buffers")


func test_from_dict_sanitizes_bad_values() -> void:
	var t := new_sim()
	t.from_dict({"cash": -50, "stations": [{"level": 9999}, {"level": -3}, {"unlocked": false}, {"unlocked": true}], "grid_level": 0})
	check(t.cash >= 0.0, "cash clamped")
	check_eq(int(t.stations[0]["level"]), 100, "level clamped high")
	check_eq(int(t.stations[1]["level"]), 1, "level clamped low")
	check(not t.stations[3]["unlocked"], "cannot be unlocked past a locked station")
	check_eq(t.grid_level, 1)


func test_supply_is_demand_driven() -> void:
	var s := new_sim()
	s.cash = 20.0
	run(s, 30.0)
	# saw is manual and idle: supply only stocks the reorder target
	check_near(float(s.buffers["log"]), s.supply_target_stock(), 0.0001, "stock at target")
	check(s.cash >= 20.0 - s.supply_target_stock() - 0.0001, "starting cash not sunk into inventory")
	s.stations[1]["level"] = 40
	check(s.supply_target_stock() <= s.capacity("log"), "target bounded by storage")


## Regression: a step could move at most one buffer's capacity, so long steps
## (offline replay, frame hitches) and fast late-game machines with small
## storage lost most of their output. The flow step must be step-size
## independent and equal the analyzer's steady state.
func test_step_size_independence_late_game_small_storage() -> void:
	var lv := {"log_supply": 66, "saw": 80, "planer": 80, "cnc": 80, "assembly": 68, "paint": 57, "packer": 57, "dock": 75}
	var rates := []
	for dt in [0.1, 1.0, 10.0, 60.0]:
		var s := new_sim()
		automate_all(s)
		s.cash = 1e9
		for i in s.station_count():
			s.stations[i]["level"] = int(lv[String(s.sdef(i)["id"])])
		s.grid_level = 40
		s._update_energy()
		run(s, 240.0, dt)
		var c0 := s.cash
		run(s, 600.0, dt)
		rates.append((s.cash - c0) / 600.0)
		if dt == 0.1:
			check_rel(float(rates[0]), float(BottleneckAnalyzer.analyze(s)["income_per_sec"]), 0.01, "dt 0.1 equals analyzer")
		for r in s.buffers.keys():
			check(float(s.buffers[r]) >= 0.0 and float(s.buffers[r]) <= s.capacity(r) + 0.0001, "buffer %s in range at dt %s" % [r, dt])
	for k in range(1, rates.size()):
		check_rel(float(rates[k]), float(rates[0]), 0.01, "income independent of step size (case %d)" % k)


## Surplus is sold most valuable first. Metal Works breaks the "prices rise
## along the chain" pattern (1 ingot -> 3 parts), so check that the sim
## matches the analyzer's price-ordered steady state on every factory.
func test_surplus_priority_matches_analyzer_on_all_factories() -> void:
	for id in ["wood_workshop", "metal_works", "food_plant"]:
		var s := new_sim(id)
		automate_all(s)
		s.cash = 1e9
		for i in s.station_count():
			s.stations[i]["level"] = 5 + (i * 11) % 30
		s.grid_level = 40
		s._update_energy()
		run(s, 300.0, 1.0)
		var c0 := s.cash
		run(s, 600.0, 1.0)
		check_rel((s.cash - c0) / 600.0, float(BottleneckAnalyzer.analyze(s)["income_per_sec"]), 0.02, "%s sim vs analyzer" % id)
