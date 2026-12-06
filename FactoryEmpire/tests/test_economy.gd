extends TestCase


func test_upgrade_cost_is_geometric() -> void:
	var d := factory_def()
	var saw: Dictionary = d["stations"][1]
	for lv in [1, 5, 20, 60, 99]:
		check_rel(EconomyRules.upgrade_cost(saw, lv + 1) / EconomyRules.upgrade_cost(saw, lv), float(saw["upgrade_growth"]), 0.000001, "growth lv%d" % lv)
	check_rel(EconomyRules.upgrade_cost_bulk(saw, 1, 3), EconomyRules.upgrade_cost(saw, 1) + EconomyRules.upgrade_cost(saw, 2) + EconomyRules.upgrade_cost(saw, 3), 0.000001, "bulk")


func test_rate_multiplier_monotonic_with_milestones() -> void:
	var e := econ()
	check_near(EconomyRules.rate_mult(1, e), 1.0, 0.0000001, "lv1")
	var prev := 0.0
	for lv in range(1, 101):
		var m := EconomyRules.rate_mult(lv, e)
		check(m > prev, "monotonic at %d" % lv)
		prev = m
	# milestone at 10 doubles on top of linear growth
	check_near(EconomyRules.rate_mult(10, e), (1.0 + 0.2 * 9) * 2.0, 0.00001, "lv10 milestone")
	check(EconomyRules.rate_mult(100, e) < 1000.0, "bounded growth at lv100")


func test_tiers() -> void:
	var e := econ()
	check_eq(EconomyRules.tier_index(1, e), 0)
	check_eq(EconomyRules.tier_index(9, e), 0)
	check_eq(EconomyRules.tier_index(10, e), 1)
	check_eq(EconomyRules.tier_index(25, e), 2)
	check_eq(EconomyRules.tier_index(50, e), 3)
	check_eq(EconomyRules.tier_index(75, e), 4)
	check_eq(EconomyRules.tier_index(100, e), 5)


func test_negative_balance_prevented() -> void:
	var s := new_sim()
	s.cash = 5.0
	check(not s.upgrade_station(1, 1) or s.cash >= 0.0, "upgrade")
	s.cash = 1.0
	var lv: int = s.stations[1]["level"]
	check(not s.upgrade_station(1), "cannot afford")
	check_eq(int(s.stations[1]["level"]), lv, "level unchanged")
	check_near(s.cash, 1.0, 0.0000001, "cash unchanged")
	check(not s.unlock_station(2), "cannot unlock")
	check(not s.automate_station(1), "cannot automate")
	check(not s.upgrade_grid(), "cannot grid")
	check(not s.upgrade_warehouse("raw"), "cannot warehouse")
	check(s._spend(-5.0) == false, "negative spend rejected")
	# random action fuzz: balance never negative
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	s.cash = 500.0
	for k in 3000:
		match rng.randi() % 6:
			0: s.upgrade_station(rng.randi() % s.station_count())
			1: s.unlock_station(s.next_locked_index())
			2: s.automate_station(rng.randi() % s.station_count())
			3: s.upgrade_grid()
			4: s.upgrade_warehouse(["raw", "wip", "finished"][rng.randi() % 3])
			5: s.tap_station(rng.randi() % s.station_count())
		s.step(0.1)
		if s.cash < 0.0:
			check(false, "cash negative at step %d" % k)
			break
	check(s.cash >= 0.0, "final cash >= 0")


func test_cannot_skip_unlock_order() -> void:
	var s := new_sim()
	s.cash = 1e12
	check(not s.unlock_station(3), "cnc before planer refused")
	check(s.unlock_station(2), "planer ok")
	check(s.unlock_station(3), "cnc ok")


func test_level_cap() -> void:
	var s := new_sim()
	s.cash = 1e30
	s.stations[1]["level"] = 100
	check(not s.upgrade_station(1), "cap 100")
	s.stations[1]["level"] = 99
	check(not s.upgrade_station(1, 2), "bulk over cap refused")
	check(s.upgrade_station(1, 1), "to 100 ok")


func test_big_number_format() -> void:
	check_eq(BigNum.fmt(0), "0")
	check_eq(BigNum.fmt(999), "999")
	check_eq(BigNum.fmt(1500), "1.50K")
	check_eq(BigNum.fmt(999999), "999K")
	check_eq(BigNum.fmt(1000000), "1.00M")
	check_eq(BigNum.fmt(2.5e9), "2.50B")
	check_eq(BigNum.fmt(1e33), "1.00Dc")
	check_eq(BigNum.fmt(1e36), "1.00aa")
	check_eq(BigNum.fmt(-1500), "-1.50K")
	check_eq(BigNum.fmt(2.5), "2.5")
	check_eq(BigNum.money(12345), "$12.3K")


func test_big_number_math_stays_finite() -> void:
	var s := new_sim()
	s.cash = 1e250
	automate_all(s)
	for i in s.station_count():
		s.stations[i]["level"] = 100
	s._update_energy()
	run(s, 5.0)
	check(not is_inf(s.cash) and not is_nan(s.cash), "cash finite")
	check(s.cash >= 1e250, "cash did not drop")
	var c := s.upgrade_cost(1, 1)
	check(not is_nan(c), "cost finite")
