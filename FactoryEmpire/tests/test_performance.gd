extends TestCase
## Headless CPU cost of the simulation. These are desktop container numbers,
## NOT Android device measurements.


func test_sim_step_cost() -> void:
	var s := new_sim()
	s.cash = 1e9
	automate_all(s)
	s.grid_level = 30
	s._update_energy()
	var n := 20000
	var t0 := Time.get_ticks_usec()
	for k in n:
		s.step(0.1)
	var us := float(Time.get_ticks_usec() - t0) / float(n)
	print("      sim step (8 stations): %.2f us/step" % us)
	check(us < 500.0, "step under 0.5 ms (%.1f us)" % us)


func test_long_run_stability() -> void:
	# 24 simulated hours with every station running: values stay finite and
	# buffers within capacity.
	var s := new_sim()
	s.cash = 1e6
	automate_all(s)
	s.grid_level = 25
	s._update_energy()
	run(s, 24.0 * 3600.0, 2.0)
	check(not is_nan(s.cash) and not is_inf(s.cash), "cash finite")
	for r in s.buffers.keys():
		check(float(s.buffers[r]) <= s.capacity(r) + 0.0001, "buffer %s within cap" % r)
		check(float(s.buffers[r]) >= 0.0, "buffer %s non-negative" % r)
