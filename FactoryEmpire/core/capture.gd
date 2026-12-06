extends Node
## Debug-only screenshot/scenario tool used for visual QA and store
## screenshots. Activated only by user command-line arguments in debug builds:
##   godot --path . -- --scenario=mid --view=upgrades --shot=res://reports/shots/x.png
## Scenarios build a game state through the normal simulation API (no fake
## rendering), let the factory run, then capture the real rendered frame.

var main: Node
var args := {}
var _frames := 0


func setup(main_node: Node) -> void:
	main = main_node
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	Game.autosave_enabled = false
	if args.has("lang"):
		Loc.set_language(String(args["lang"]))
	if args.has("lowperf"):
		Game.settings["low_perf"] = true
	_build_scenario(String(args.get("scenario", "fresh")))


func _build_scenario(name: String) -> void:
	Game.new_game_state()
	var s := Game.sim
	match name:
		"fresh":
			pass
		"early":
			s.cash = 60.0
			s.automate_station(1)
			s.automate_station(s.dock_index())
			s.cash = 45.0
			Game.quests.main_index = 3
		"mid":
			s.cash = 1e5
			for i in [1, s.dock_index()]:
				s.automate_station(i)
			for i in range(2, 4):
				s.unlock_station(i)
				s.automate_station(i)
			for i in s.station_count():
				s.upgrade_station(i, 9 if i != 3 else 4)
			s.upgrade_grid(); s.upgrade_grid(); s.upgrade_grid()
			s.upgrade_warehouse("wip")
			s.cash = 2450.0
			Game.quests.main_index = 12
		"late":
			s.cash = 1e12
			for i in s.station_count():
				s.stations[i]["unlocked"] = true
				s.automate_station(i)
			var lv := [60, 52, 48, 30, 27, 26, 25, 76]
			for i in s.station_count():
				s.stations[i]["level"] = lv[i]
			s.stations[2]["level"] = 100
			s.grid_level = 26
			s.warehouse_levels = {"raw": 12, "wip": 12, "finished": 12}
			s._update_energy()
			s.cash = 3.7e8
			Game.quests.main_index = 19
	# let the line fill up so belts and machines show their real state
	for k in 600:
		s.step(0.1)
	s.events.clear()


func _process(_d: float) -> void:
	_frames += 1
	if _frames == 5:
		match String(args.get("view", "")):
			"upgrades":
				main._show_tab("upgrades")
			"quests":
				main._show_tab("quests")
			"settings":
				main._show_settings()
			"offline":
				var rep := {"seconds": 5 * 3600.0, "raw_seconds": 5 * 3600.0 + 1200, "cash_gained": 18450.0, "units_sold": 6120.0, "efficiency": 0.6, "capped": false}
				main._show_offline(rep)
			"dev":
				main._show_dev()
		var v := String(args.get("view", ""))
		if v.begins_with("sheet"):
			main._open_sheet(int(v.substr(5)))
	if _frames == int(args.get("frames", "90")) and args.has("shot"):
		var img := get_viewport().get_texture().get_image()
		var path := String(args["shot"])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		img.save_png(ProjectSettings.globalize_path(path))
		print("shot saved: ", path, " ", img.get_size())
		var view_draw := -1
		var main := get_tree().root.get_node_or_null("Main")
		if main != null and main.get("view") != null:
			view_draw = int(main.view.draw_usec_avg)
			print("static_redraws=%d frames=%d" % [main.view.static_redraws, _frames])
		print("render stats: fps=%d static_mem=%.1fMB nodes=%d sim_step_us=%d view_draw_avg_us=%d" % [Engine.get_frames_per_second(),
			OS.get_static_memory_usage() / 1048576.0, get_tree().get_node_count(), Game.last_step_usec, view_draw])
		get_tree().quit()
