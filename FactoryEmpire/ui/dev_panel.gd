class_name DevPanel
extends RefCounted
## Developer panel. Only reachable when OS.is_debug_build() is true; release
## exports compile it in but the entry point refuses to open it.


static func open(main) -> void:
	if not OS.is_debug_build():
		return
	main._modal(func(v: VBoxContainer, close: Callable):
		v.add_child(UIKit.label(Loc.t("dev.title"), 40, Color("#bb8fce"), HORIZONTAL_ALIGNMENT_CENTER))
		var stats := UIKit.label("", 26, UIKit.MUTED)
		v.add_child(stats)
		var speed_l := UIKit.label(Loc.t("dev.speed", [Game.sim_speed]), 30)
		v.add_child(speed_l)
		var sh := HBoxContainer.new()
		v.add_child(sh)
		for s in [1.0, 5.0, 20.0, 100.0]:
			var sp: float = s
			var b := UIKit.button("x%d" % int(sp), func():
				Game.sim_speed = sp
				speed_l.text = Loc.t("dev.speed", [sp]), Color("#5b2c6f"), 28, 80)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sh.add_child(b)
		var g := GridContainer.new()
		g.columns = 2
		v.add_child(g)
		var actions := [
			[Loc.t("dev.cash") + " $1K", func(): Game.sim.cash += 1000.0],
			[Loc.t("dev.cash") + " $1M", func(): Game.sim.cash += 1e6],
			[Loc.t("dev.unlock"), func():
				for i in Game.sim.station_count():
					Game.sim.stations[i]["unlocked"] = true
					Game.sim.stations[i]["automated"] = true
				Game.sim._update_energy()],
			[Loc.t("dev.levels"), func():
				for i in Game.sim.station_count():
					Game.sim.stations[i]["level"] = mini(int(Game.sim.stations[i]["level"]) + 10, Game.sim.level_cap())
				Game.sim._update_energy()],
			[Loc.t("dev.offline"), func():
				close.call()
				var rep := OfflineEngine.simulate(Game.sim, 3600.0, Config.economy)
				rep["raw_seconds"] = 3600.0
				Game.pending_offline = rep
				Game.offline_report.emit(rep)],
			[Loc.t("dev.corrupt"), func():
				Game.save_now()
				Game.save_now()
				var f := FileAccess.open(Game.saver.main_path(), FileAccess.WRITE)
				f.store_string("{corrupted")
				f.close()
				var r := Game.saver.read()
				Game.notify.emit("recovery: %s (%s)" % [str(r["ok"]), str(r.get("source", ""))], "warn" if r["ok"] else "bad")
				Game.save_now()],
			[Loc.t("dev.save"), func():
				Game.notify.emit(Loc.t("toast.saved") + ": " + str(Game.save_now()), "info")],
		]
		for a in actions:
			var b2 := UIKit.button(a[0], a[1], Color("#5b2c6f"), 26, 84)
			b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(b2)
		var log_l := UIKit.label("", 22, UIKit.MUTED)
		v.add_child(log_l)
		var upd := func():
			stats.text = Loc.t("dev.stats", [Game.last_step_usec, Engine.get_frames_per_second(), main.get_tree().get_node_count()]) \
				+ "\nE: %.2f  kW %.1f/%.1f  t=%ds" % [Game.sim.energy_factor, Game.sim.energy_demand, Game.sim.energy_capacity, int(Game.sim.time_played)]
			var lines := []
			for e in Analytics.recent.slice(maxi(0, Analytics.recent.size() - 5)):
				lines.append("%s %s" % [e["e"], JSON.stringify(e["p"])])
			log_l.text = "\n".join(lines)
		upd.call()
		var timer := Timer.new()
		timer.wait_time = 0.5
		timer.autostart = true
		timer.timeout.connect(upd)
		v.add_child(timer)
		v.add_child(UIKit.button(Loc.t("dev.close"), close, UIKit.PANEL_LIGHT)))
