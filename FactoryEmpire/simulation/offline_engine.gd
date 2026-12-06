class_name OfflineEngine
extends RefCounted
## Offline Income Engine.
##
## Instead of multiplying a displayed income rate, the absence is replayed
## through the real FactorySim (large flow steps, reduced efficiency), so
## storage limits, raw material costs, manual stations and energy all apply.
## Manual stations do not work while the player is away.


## Returns the elapsed seconds that may be credited, with clock protection.
## A clock moved backwards never deletes progress: it simply yields 0.
static func creditable_seconds(last_unix: float, now_unix: float, econ: Dictionary, bonus_hours: float = 0.0) -> Dictionary:
	var o: Dictionary = econ.get("offline", {})
	var max_s := (float(o.get("max_hours", 8.0)) + bonus_hours) * 3600.0
	var tolerance := float(o.get("clock_rollback_tolerance_s", 120.0))
	var raw := now_unix - last_unix
	var suspicious := false
	if last_unix <= 0.0:
		raw = 0.0
	elif raw < -tolerance:
		suspicious = true
		raw = 0.0
	raw = maxf(0.0, raw)
	return {"seconds": minf(raw, max_s), "raw_seconds": raw, "capped": raw > max_s, "suspicious": suspicious}


## Simulates `seconds` of offline production on `sim` in place.
## Returns a report used by the "welcome back" screen.
static func simulate(sim: FactorySim, seconds: float, econ: Dictionary) -> Dictionary:
	var eff := float(econ.get("offline", {}).get("efficiency", 0.6))
	var report := {
		"seconds": seconds,
		"cash_gained": 0.0,
		"units_sold": 0.0,
		"produced": {},
		"efficiency": eff,
	}
	if seconds < 1.0:
		return report
	# manual work charge does not continue offline
	for s in sim.stations:
		s["charge"] = 0.0
	var cash0 := sim.cash
	var sold0 := float(sim.stats["sold_units"])
	var prod0: Dictionary = sim.stats["produced"].duplicate()
	var prev_mult := sim.prod_mult
	sim.prod_mult = prev_mult * eff
	# FactorySim.step is a flow step (step-size independent, tested), so a
	# long absence can be replayed in a few hundred large steps.
	var dt := clampf(seconds / 500.0, 0.5, 60.0)
	var t := 0.0
	while t < seconds:
		var h := minf(dt, seconds - t)
		sim.step(h)
		t += h
	sim.prod_mult = prev_mult
	for i in sim.stations.size():
		sim.stations[i]["charge"] = 0.0
	sim.reset_income_window()
	report["cash_gained"] = maxf(0.0, sim.cash - cash0)
	report["units_sold"] = float(sim.stats["sold_units"]) - sold0
	var produced := {}
	for r in prod0.keys():
		var dlt: float = float(sim.stats["produced"][r]) - float(prod0[r])
		if dlt > 0.0:
			produced[r] = dlt
	report["produced"] = produced
	return report
