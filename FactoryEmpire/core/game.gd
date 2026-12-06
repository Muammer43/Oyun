extends Node
## Game: owns the simulation, drives it with a fixed timestep, handles
## player actions, quests, autosave, offline income and lifecycle events.
## UI code only calls the action methods below and listens to signals.

signal changed                      # periodic UI refresh (~5 Hz) and after actions
signal notify(text: String, kind: String)
signal offline_report(report: Dictionary)
signal station_upgraded(index: int, tier_up: bool)

const FACTORY_ID := "wood_workshop"
const UI_REFRESH_S := 0.2

var sim: FactorySim
var quests: QuestTracker
var saver: SaveManager
var settings: Dictionary = {"lang": "", "vibration": true, "low_perf": false}
var meta: Dictionary = {"first_open_done": false, "tutorial_done": false}

var sim_speed: float = 1.0          # developer panel only
var autosave_enabled := true
var last_bottleneck := -1
var last_step_usec := 0             # profiling: cost of the last frame's sim work
var pending_offline: Dictionary = {}

var _acc := 0.0
var _ui_acc := 0.0
var _save_acc := 0.0
var _analysis_acc := 0.0
var _paused_at_unix := 0.0
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	saver = SaveManager.new("user://")
	new_game_state()
	var loaded := saver.read()
	if loaded["ok"]:
		apply_save(loaded["data"])
		if loaded.get("recovered", false):
			notify.emit.call_deferred(Loc.t("save.recovered"), "warn")
		_apply_offline(float(loaded["saved_at"]))
	else:
		if String(loaded.get("error", "")) == "no_valid_save":
			notify.emit.call_deferred(Loc.t("save.corrupt_new"), "warn")
	if not meta["first_open_done"]:
		meta["first_open_done"] = true
		Analytics.log_event("first_open")
		Analytics.log_event("tutorial_start")
	Analytics.log_event("session_start", {"factory_level": sim.factory_level()})
	last_bottleneck = int(BottleneckAnalyzer.analyze(sim)["bottleneck"])


func new_game_state() -> void:
	sim = FactorySim.new()
	sim.setup(Config.factory(FACTORY_ID), Config.economy)
	quests = QuestTracker.new()
	quests.setup(Config.quests)


func reset_game() -> void:
	saver.delete_all()
	new_game_state()
	meta = {"first_open_done": true, "tutorial_done": false}
	last_bottleneck = -1
	save_now()
	changed.emit()


# ------------------------------------------------------------------ loop

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var dt_sim := float(Config.economy.get("sim_dt", 0.1))
	_acc += delta * sim_speed
	var steps := 0
	while _acc >= dt_sim and steps < 60:
		sim.step(dt_sim)
		_acc -= dt_sim
		steps += 1
	if _acc >= dt_sim:
		# Very low FPS / long hitch: integrate the remainder in one coarse step
		# so production stays consistent with wall-clock time.
		sim.step(_acc)
		_acc = 0.0
	last_step_usec = Time.get_ticks_usec() - t0
	_drain_events()

	_analysis_acc += delta
	if _analysis_acc >= 1.0:
		_analysis_acc = 0.0
		var a := BottleneckAnalyzer.analyze(sim)
		if int(a["bottleneck"]) != last_bottleneck and int(a["bottleneck"]) >= 0:
			Analytics.log_event("bottleneck_detected", {"station": sim.sdef(int(a["bottleneck"]))["id"]})
			last_bottleneck = int(a["bottleneck"])

	_ui_acc += delta
	if _ui_acc >= UI_REFRESH_S:
		_ui_acc = 0.0
		changed.emit()

	_save_acc += delta
	if autosave_enabled and _save_acc >= float(Config.economy.get("autosave_seconds", 30)):
		save_now()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			# desktop keeps simulating while unfocused: only save
			if sim != null:
				save_now()
		NOTIFICATION_APPLICATION_PAUSED:
			# mobile: the main loop stops while in background
			if sim != null:
				save_now()
				_paused_at_unix = Time.get_unix_time_from_system()
		NOTIFICATION_APPLICATION_RESUMED:
			if sim != null and _paused_at_unix > 0.0:
				var away := Time.get_unix_time_from_system() - _paused_at_unix
				_paused_at_unix = 0.0
				if away >= 60.0:
					_apply_offline(Time.get_unix_time_from_system() - away)
		NOTIFICATION_WM_CLOSE_REQUEST:
			if sim != null:
				Analytics.log_event("session_end", {"played_s": int(sim.time_played)})
				save_now()
			get_tree().quit()


func _apply_offline(last_unix: float) -> void:
	var c := OfflineEngine.creditable_seconds(last_unix, Time.get_unix_time_from_system(), Config.economy)
	if c["suspicious"]:
		Analytics.log_event("clock_anomaly", {})
	if float(c["seconds"]) < 60.0:
		return
	var rep := OfflineEngine.simulate(sim, float(c["seconds"]), Config.economy)
	rep["capped"] = c["capped"]
	rep["raw_seconds"] = c["raw_seconds"]
	if float(rep["cash_gained"]) > 0.0 or float(rep["units_sold"]) > 0.0:
		pending_offline = rep
		offline_report.emit.call_deferred(rep)
	_dirty = true


func claim_offline() -> void:
	if pending_offline.is_empty():
		return
	# income was already credited by the simulation itself; claiming only
	# acknowledges it (the rewarded-ad doubling hooks in here in V0.5).
	Analytics.log_event("offline_income_claimed", {"seconds": int(pending_offline["seconds"]), "cash": pending_offline["cash_gained"]})
	pending_offline = {}
	save_now()


# ------------------------------------------------------------------ actions

func _with_bottleneck_check(action: Callable) -> bool:
	var before := BottleneckAnalyzer.analyze(sim)
	var ok: bool = action.call()
	if ok:
		var after := BottleneckAnalyzer.analyze(sim)
		if int(before["bottleneck"]) >= 0 and int(after["bottleneck"]) != int(before["bottleneck"]) \
				and float(after["income_per_sec"]) > float(before["income_per_sec"]) * 1.0001:
			sim.stats["bottlenecks_resolved"] = int(sim.stats["bottlenecks_resolved"]) + 1
			Analytics.log_event("bottleneck_resolved", {"station": sim.sdef(int(before["bottleneck"]))["id"]})
			notify.emit(Loc.t("toast.bottleneck_resolved"), "good")
		_dirty = true
		_drain_events()
		changed.emit()
		_vibrate(25)
	return ok


func upgrade_station(i: int, count: int = 1) -> bool:
	return _with_bottleneck_check(func(): return sim.upgrade_station(i, count))


func unlock_station(i: int) -> bool:
	return _with_bottleneck_check(func(): return sim.unlock_station(i))


func automate_station(i: int) -> bool:
	return _with_bottleneck_check(func(): return sim.automate_station(i))


func upgrade_warehouse(cat: String) -> bool:
	return _with_bottleneck_check(func(): return sim.upgrade_warehouse(cat))


func upgrade_grid() -> bool:
	return _with_bottleneck_check(func(): return sim.upgrade_grid())


func tap_station(i: int) -> bool:
	var ok := sim.tap_station(i)
	if ok:
		_drain_events()
		_vibrate(10)
	return ok


func claim_quest() -> float:
	var q := quests.current()
	var r := quests.claim(sim)
	if r >= 0.0:
		Analytics.log_event("quest_completed", {"id": q.get("id", "")})
		if q.get("tutorial", false) and not quests.current().get("tutorial", false) and not meta["tutorial_done"]:
			meta["tutorial_done"] = true
			Analytics.log_event("tutorial_complete")
		notify.emit(Loc.t("toast.quest_reward", [BigNum.money(r)]), "good")
		_dirty = true
		save_now()
		changed.emit()
	return r


func set_setting(key: String, value) -> void:
	settings[key] = value
	if key == "lang":
		Loc.set_language(String(value))
	if key == "low_perf":
		Engine.max_fps = 30 if value else 60
	save_now()
	changed.emit()


func _vibrate(ms: int) -> void:
	if settings.get("vibration", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _drain_events() -> void:
	for e in sim.events:
		var t := String(e["type"])
		match t:
			"machine_upgraded":
				Analytics.log_event("machine_upgraded", {"station": e["station"], "level": e["level"]})
				var idx := _index_of(String(e["station"]))
				station_upgraded.emit(idx, bool(e.get("tier_up", false)))
			"machine_purchased", "automation_unlocked", "production_started":
				Analytics.log_event(t, {"station": e["station"]})
			_:
				Analytics.log_event(t, e)
	sim.events.clear()


func _index_of(id: String) -> int:
	for i in sim.station_count():
		if String(sim.sdef(i)["id"]) == id:
			return i
	return -1


# ------------------------------------------------------------------ save

func build_save() -> Dictionary:
	return {
		"factory": sim.to_dict(),
		"quests": quests.to_dict(),
		"settings": settings.duplicate(),
		"meta": meta.duplicate(),
	}


func apply_save(d: Dictionary) -> void:
	var f: Dictionary = d.get("factory", {})
	if String(f.get("factory_id", FACTORY_ID)) == FACTORY_ID:
		sim.from_dict(f)
	quests.from_dict(d.get("quests", {}))
	var s: Dictionary = d.get("settings", {})
	for k in s.keys():
		settings[k] = s[k]
	var m: Dictionary = d.get("meta", {})
	for k in m.keys():
		meta[k] = m[k]
	if String(settings.get("lang", "")) != "":
		Loc.set_language(String(settings["lang"]))
	Engine.max_fps = 30 if settings.get("low_perf", false) else 60


func save_now() -> bool:
	_save_acc = 0.0
	_dirty = false
	return saver.write(build_save(), Time.get_unix_time_from_system())
