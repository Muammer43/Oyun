class_name TestCase
extends RefCounted
## Minimal assertion base for headless tests (no third-party framework).

var failures: Array = []
var checks: int = 0
var current_test: String = ""


func _fail(msg: String) -> void:
	failures.append("%s: %s" % [current_test, msg])


func check(cond: bool, msg: String = "condition false") -> void:
	checks += 1
	if not cond:
		_fail(msg)


func check_eq(a, b, msg: String = "") -> void:
	checks += 1
	if a != b:
		_fail("%s expected %s == %s" % [msg, str(a), str(b)])


func check_near(a: float, b: float, tol: float, msg: String = "") -> void:
	checks += 1
	if absf(a - b) > tol:
		_fail("%s expected %f ~= %f (tol %f)" % [msg, a, b, tol])


func check_rel(a: float, b: float, rel: float, msg: String = "") -> void:
	checks += 1
	var denom := maxf(absf(b), 0.000001)
	if absf(a - b) / denom > rel:
		_fail("%s expected %f within %.1f%% of %f" % [msg, a, rel * 100.0, b])


# ---- shared fixtures

static func econ() -> Dictionary:
	return _json("res://config/economy.json")


static func factory_def(id: String = "wood_workshop") -> Dictionary:
	return _json("res://config/factories/%s.json" % id)


static func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func new_sim(id: String = "wood_workshop") -> FactorySim:
	var s := FactorySim.new()
	s.setup(factory_def(id), econ())
	return s


## Fully automates and unlocks a chain up to process index `upto`.
static func automate_all(s: FactorySim, upto: int = 999) -> void:
	for i in s.station_count():
		if i < s.station_count() - 1 and s.is_process(i) and i > upto:
			continue
		s.stations[i]["unlocked"] = true
		s.stations[i]["automated"] = true
	s._update_energy()


static func run(s: FactorySim, seconds: float, dt: float = 0.1) -> void:
	var t := 0.0
	while t < seconds - 0.00001:
		s.step(dt)
		t += dt
