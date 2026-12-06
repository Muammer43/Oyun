extends SceneTree
## Headless test runner:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exit code 0 = all passed. Writes reports/test_results.json.

const SUITES := [
	"res://tests/test_economy.gd",
	"res://tests/test_simulation.gd",
	"res://tests/test_bottleneck.gd",
	"res://tests/test_offline.gd",
	"res://tests/test_save.gd",
	"res://tests/test_quests.gd",
	"res://tests/test_performance.gd",
]


func _initialize() -> void:
	var total_checks := 0
	var total_fail := 0
	var results := []
	var filter := OS.get_environment("TEST_FILTER")
	for path in SUITES:
		var script: GDScript = load(path)
		if script == null:
			printerr("cannot load ", path)
			total_fail += 1
			continue
		var suite = script.new()
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			if filter != "" and not name.contains(filter):
				continue
			suite.current_test = name
			var before_fail: int = suite.failures.size()
			var t0 := Time.get_ticks_usec()
			suite.call(name)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var ok: bool = suite.failures.size() == before_fail
			results.append({"suite": path.get_file(), "test": name, "passed": ok, "ms": ms,
				"failures": suite.failures.slice(before_fail)})
			print(("  PASS " if ok else "  FAIL ") + path.get_file() + "::" + name + " (%.1f ms)" % ms)
			if not ok:
				for f in suite.failures.slice(before_fail):
					printerr("      ", f)
		total_checks += suite.checks
		total_fail += suite.failures.size()
	var passed := results.filter(func(r): return r["passed"]).size()
	print("\nTESTS: %d/%d passed, %d checks, %d failed checks" % [passed, results.size(), total_checks, total_fail])
	var out := {"engine": Engine.get_version_info()["string"], "date": Time.get_datetime_string_from_system(true),
		"passed": passed, "total": results.size(), "checks": total_checks, "failed_checks": total_fail, "results": results}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://reports"))
	var f := FileAccess.open("res://reports/test_results.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	quit(0 if total_fail == 0 else 1)
