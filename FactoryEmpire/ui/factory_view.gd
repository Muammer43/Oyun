class_name FactoryView
extends Node2D
## Isometric 2.5D view of the factory. Purely a *reader* of FactorySim
## state: machines animate according to their real utilization, belts carry
## items according to real buffer levels, the dock emits the real revenue.
## All art is procedural vector drawing (no external assets).

signal station_tapped(index: int)

const SPACING := 4.0           # iso tiles between stations
const TILE_W := 64.0           # half tile width in px
const TILE_H := 32.0           # half tile height in px
const GRID := [Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(8, 4), Vector2(8, 8), Vector2(12, 8), Vector2(12, 12), Vector2(16, 12)]
const TIER_TRIM := [Color("#9aa5b1"), Color("#5dade2"), Color("#e67e22"), Color("#2ecc71"), Color("#1abc9c"), Color("#f4d03f")]
const MAX_BELT_ITEMS := 9
const MAX_EFFECTS := 40

var camera: Camera2D
var highlight_station := -1      # tutorial pointer target
var selected_station := -1
var low_perf := false

var _phase: Array = []           # per-station animation phase
var _belt_phase: Array = []
var _time := 0.0
var _effects: Array = []         # {pos, t, life, kind, text, color}
var _last_earned := 0.0
var _money_acc_t := 0.0
var _truck_t := 0.0
var _font: Font

# input
var _touches := {}
var _drag_start := Vector2.ZERO
var _dragging := false
var _pinch_dist := 0.0


func _ready() -> void:
	_font = ThemeDB.fallback_font
	camera = Camera2D.new()
	camera.zoom = Vector2(1.55, 1.55)
	add_child(camera)
	camera.make_current()
	var floor_node := FloorLayer.new()
	floor_node.view = self
	floor_node.z_index = -10
	add_child(floor_node)
	frame_factory(false)
	_last_earned = float(Game.sim.stats["earned_total"])
	_ensure_phases()


func _ensure_phases() -> void:
	while _phase.size() < Game.sim.station_count():
		_phase.append(0.0)
		_belt_phase.append(0.0)


func world_pos(i: int) -> Vector2:
	var g: Vector2 = GRID[mini(i, GRID.size() - 1)]
	return iso(g.x, g.y)


static func iso(gx: float, gy: float) -> Vector2:
	return Vector2((gx - gy) * TILE_W, (gx + gy) * TILE_H)


func dock_slot() -> int:
	return mini(Game.sim.end_station_index() + 2, GRID.size() - 1)


func bounds() -> Rect2:
	var r := Rect2(world_pos(0), Vector2.ZERO)
	for i in dock_slot() + 1:
		r = r.expand(world_pos(i))
	return r.grow(260)


## Fits the active production line between the HUD and the navigation bar.
func frame_factory(animated: bool = true) -> void:
	var top_hud := 400.0
	var bottom_hud := 160.0
	var vp := get_viewport_rect().size
	var avail_h := vp.y - top_hud - bottom_hud
	var span := world_pos(dock_slot()).y - world_pos(0).y + 300.0
	var z := clampf(avail_h / span, 0.8, 1.9)
	z = minf(z, vp.x / 620.0)
	var mid := (world_pos(0) + world_pos(dock_slot())) * 0.5 + Vector2(0, -20)
	var screen_offset := ((top_hud + vp.y - bottom_hud) * 0.5 - vp.y * 0.5) / z
	var target := mid - Vector2(0, screen_offset)
	if animated:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(camera, "zoom", Vector2(z, z), 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(camera, "position", target, 0.6).set_trans(Tween.TRANS_SINE)
	else:
		camera.zoom = Vector2(z, z)
		camera.position = target


# ---------------------------------------------------------------- process

func _process(delta: float) -> void:
	var sim := Game.sim
	_time += delta
	_ensure_phases()
	for i in sim.station_count():
		var u: float = float(sim.stations[i]["util"])
		_phase[i] = fmod(float(_phase[i]) + delta * (0.3 + 2.5 * u) * (1.0 if u > 0.001 else 0.0), 1000.0)
		_belt_phase[i] = fmod(float(_belt_phase[i]) + delta * 0.45 * u, 1.0)
	_truck_t += delta * (0.25 + 0.6 * float(sim.stations[sim.dock_index()]["util"]))
	# floating revenue text from the real sales
	_money_acc_t += delta
	if _money_acc_t >= 1.6:
		_money_acc_t = 0.0
		var earned := float(sim.stats["earned_total"])
		var gained := earned - _last_earned
		_last_earned = earned
		if gained > 0.0:
			add_effect(world_pos(dock_slot()) + Vector2(0, -130), "money", "+" + BigNum.money(gained), Color("#2ecc71"))
	for e in _effects:
		e["t"] = float(e["t"]) + delta
	_effects = _effects.filter(func(e): return float(e["t"]) < float(e["life"]))
	_clamp_camera()
	_redraw_acc += delta
	if _redraw_acc >= 1.0 / REDRAW_HZ - 0.002:
		_redraw_acc = 0.0
		# publish the script time of the previous redraw tick
		if _frame_usec > 0:
			draw_usec = _frame_usec
			draw_usec_avg = float(draw_usec) if draw_usec_avg <= 0.0 else lerpf(draw_usec_avg, float(draw_usec), 0.1)
		_frame_usec = 0
		_refresh_layers()


func add_effect(pos: Vector2, kind: String, text: String = "", color: Color = Color.WHITE) -> void:
	if _effects.size() >= MAX_EFFECTS:
		_effects.pop_front()
	_effects.append({"pos": pos, "t": 0.0, "life": 1.4 if kind == "money" else 0.9, "kind": kind, "text": text, "color": color})


func on_station_upgraded(i: int, tier_up: bool) -> void:
	if i < 0:
		return
	add_effect(world_pos(i) + Vector2(0, -40), "ring", "", TIER_TRIM[EconomyRules.tier_index(int(Game.sim.stations[i]["level"]), Game.sim.econ)])
	if tier_up:
		add_effect(world_pos(i) + Vector2(0, -40), "burst", "", Color("#f4d03f"))


# ---------------------------------------------------------------- drawing
# Every machine and every <= 1 tile belt piece owns two child layers, kept in
# depth order (world x + y): a STATIC layer that Godot keeps cached and that is
# redrawn only when its signature changes, and a DYNAMIC layer for moving
# parts redrawn at REDRAW_HZ. Labels, effects and the tutorial pointer sit on
# a top overlay layer. This keeps the per-frame script work small.

const BELT_Z := 0.3
const MACHINE_SCALE := 1.3
const PAD_HALF := 0.88 * MACHINE_SCALE
const ITEM_SCALE := 1.2
const REDRAW_HZ := 30.0         # the factory animates at 30 fps; the UI keeps the full frame rate

var draw_usec := 0              # script time spent drawing in the last redraw tick
var draw_usec_avg := 0.0        # moving average (developer panel / capture tool)
var static_redraws := 0         # how many static layers were rebuilt (diagnostics)
var _redraw_acc := 0.0
var _frame_usec := 0
var _g: Iso3D
var _art: MachineArt
var _layers := {}               # key -> {"s": Layer, "d": Layer}
var _overlay: Layer
var _cv: CanvasItem              # layer currently being drawn


class Layer:
	extends Node2D
	var view: FactoryView
	var key := ""
	var dynamic := false
	var sig := ""
	var data: Variant

	func _draw() -> void:
		view._draw_layer(self)


func _painter(target: CanvasItem) -> Iso3D:
	if _g == null:
		_g = Iso3D.new(target)
		_art = MachineArt.new(_g)
	_g.ci = target
	_g.detail = not low_perf
	_g.outline = true
	_g.scale = 1.0
	return _g


func _make_layer(key: String, dynamic: bool) -> Layer:
	var l := Layer.new()
	l.view = self
	l.key = key
	l.dynamic = dynamic
	add_child(l)
	return l


## Rebuilds the depth-sorted layer list (cheap) and requests redraws.
func _refresh_layers() -> void:
	var sim := Game.sim
	var end_idx := sim.end_station_index()
	var next_locked := sim.next_locked_index()
	var entries := []
	_collect_belts(sim, end_idx, entries)
	for i in sim.station_count():
		var slot := _slot_of(i, sim)
		if slot < 0:
			continue
		if not sim.stations[i]["unlocked"]:
			if i == next_locked:
				entries.append([_depth(slot) - 0.01, "l%d" % i, {"kind": "locked", "i": i}])
			continue
		entries.append([_depth(slot), "s%d" % i, {"kind": "station", "i": i}])
	entries.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var seen := {}
	var order := 1   # child 0 is the floor
	for e in entries:
		var key := String(e[1])
		seen[key] = true
		if not _layers.has(key):
			_layers[key] = {"s": _make_layer(key, false), "d": _make_layer(key, true)}
		var pair: Dictionary = _layers[key]
		var sl: Layer = pair["s"]
		var dl: Layer = pair["d"]
		var data: Dictionary = e[2]
		var sig := _static_sig(sim, data)
		sl.data = data
		dl.data = data
		if sig != sl.sig:
			sl.sig = sig
			sl.queue_redraw()
			static_redraws += 1
		dl.queue_redraw()
		if sl.get_index() != order:
			move_child(sl, order)
		if dl.get_index() != order + 1:
			move_child(dl, order + 1)
		order += 2
	for key2 in _layers.keys():
		if not seen.has(key2):
			(_layers[key2]["s"] as Layer).queue_free()
			(_layers[key2]["d"] as Layer).queue_free()
			_layers.erase(key2)
	if _overlay == null:
		_overlay = _make_layer("overlay", true)
	move_child(_overlay, get_child_count() - 1)
	_overlay.queue_redraw()


func _static_sig(sim: FactorySim, data: Dictionary) -> String:
	var lp := "|lp" if low_perf else ""
	match String(data["kind"]):
		"belt":
			var a: Vector2 = data["a"]
			var b: Vector2 = data["b"]
			return "%s|%s|%s|%s%s" % [a, b, data["first"], data["last"], lp]
		"station":
			var i := int(data["i"])
			var ctx := _station_ctx(sim, i)
			data["ctx"] = ctx
			return MachineArt.static_signature(String(sim.sdef(i).get("visual", "")), ctx) + "|%d|%s%s" % [_slot_of(i, sim), _faces_y(i, sim), lp]
	return "locked"


func _draw_layer(l: Layer) -> void:
	var t0 := Time.get_ticks_usec()
	var sim := Game.sim
	var g := _painter(l)
	_cv = l
	if l == _overlay:
		_draw_overlays(sim)
	else:
		var data: Dictionary = l.data
		match String(data["kind"]):
			"belt":
				_draw_belt_piece(g, sim, data, l.dynamic)
			"station":
				# static layer: the ctx its signature was computed from (kept on the layer);
				# dynamic layer: this tick's ctx
				if not l.dynamic and data.has("ctx"):
					l.set_meta("ctx", data["ctx"])
				var sctx: Dictionary = l.get_meta("ctx", {}) if not l.dynamic else {}
				_draw_station(g, sim, int(data["i"]), l.dynamic, sctx, data.get("ctx", {}))
			"locked":
				if l.dynamic:
					_draw_locked(world_pos(_slot_of(int(data["i"]), sim)), sim, int(data["i"]))
	_frame_usec += Time.get_ticks_usec() - t0


func _draw_overlays(sim: FactorySim) -> void:
	var next_locked := sim.next_locked_index()
	for i in sim.station_count():
		if sim.stations[i]["unlocked"]:
			_draw_overlay(sim, i)
		elif i == next_locked:
			_draw_locked_label(world_pos(_slot_of(i, sim)), sim, i)
	_draw_effects()
	if highlight_station >= 0:
		_draw_pointer(world_pos(_slot_of(highlight_station, sim)))


func _depth(slot: int) -> float:
	var gp: Vector2 = GRID[mini(slot, GRID.size() - 1)]
	return gp.x + gp.y


## Visual slot of a station: process stations keep their grid slot, the dock
## always sits at the last slot of the line.
func _slot_of(i: int, sim: FactorySim) -> int:
	if i == sim.dock_index():
		return dock_slot()
	return i


## Does station i face along world y (its products leave along +y)?
func _faces_y(i: int, sim: FactorySim) -> bool:
	var slot := _slot_of(i, sim)
	var d: Vector2
	if i == sim.dock_index():
		d = GRID[slot] - GRID[slot - 1]
	else:
		d = GRID[mini(slot + 1, GRID.size() - 1)] - GRID[slot]
	return absf(d.y) > absf(d.x)


func _grid_path(sim: FactorySim, from_i: int, end_idx: int) -> Array:
	var pts := [GRID[from_i]]
	if from_i == end_idx:
		for k in range(from_i + 1, dock_slot() + 1):
			pts.append(GRID[k])
	else:
		pts.append(GRID[from_i + 1])
	return pts


## Splits every belt into <= 1 tile pieces and precomputes its items.
func _collect_belts(sim: FactorySim, end_idx: int, entries: Array) -> void:
	for i in range(0, end_idx + 1):
		var gp := _grid_path(sim, i, end_idx)
		var res := String(sim.station_outputs(i).keys()[0])
		var downstream := sim.dock_index() if i == end_idx else i + 1
		# segments trimmed at the machine pads (not at intermediate corners)
		var segs := []
		var total := 0.0
		for k in gp.size() - 1:
			var a: Vector2 = gp[k]
			var b: Vector2 = gp[k + 1]
			var dir := (b - a).normalized()
			if k == 0:
				a += dir * PAD_HALF
			if k == gp.size() - 2:
				b -= dir * PAD_HALF
			var l := a.distance_to(b)
			segs.append({"a": a, "b": b, "len": l, "start": total})
			total += l
		if total <= 0.0:
			continue
		# items: count follows the real buffer fill level
		var fill := clampf(float(sim.buffers[res]) / maxf(1.0, sim.capacity(res)), 0.0, 1.0)
		var flowing := float(sim.stations[downstream]["util"]) > 0.01
		var max_items := int(total / 0.45)
		var n_items := int(round(fill * float(max_items)))
		if flowing:
			n_items = maxi(n_items, int(max_items * 0.5))
		if low_perf:
			n_items = mini(n_items, 3)
		var phase := float(_belt_phase[downstream])
		var items := []
		for k2 in n_items:
			var d: float
			if flowing:
				d = fmod(float(k2) / float(maxi(n_items, 1)) + phase, 1.0) * total
			else:
				d = total - (float(k2) + 0.5) * 0.45       # stalled: queue at the consumer
			items.append(d)
		var piece_no := 0
		for sg in segs:
			var l2: float = sg["len"]
			var pieces := maxi(1, int(ceil(l2 / 1.0)))
			for pc in pieces:
				var t0 := float(pc) / pieces
				var t1 := float(pc + 1) / pieces
				var pa: Vector2 = (sg["a"] as Vector2).lerp(sg["b"], t0)
				var pb: Vector2 = (sg["a"] as Vector2).lerp(sg["b"], t1)
				var mine := []
				for d2 in items:
					var local := float(d2) - float(sg["start"])
					if local >= l2 * t0 and local < l2 * t1:
						mine.append((sg["a"] as Vector2).lerp(sg["b"], local / maxf(l2, 0.0001)))
				var mid := (pa + pb) * 0.5
				entries.append([mid.x + mid.y, "b%d_%d" % [i, piece_no], {"kind": "belt", "a": pa, "b": pb, "items": mine, "res": res,
					"phase": phase, "first": pc == 0, "last": pc == pieces - 1}])
				piece_no += 1


func _draw_belt_piece(g: Iso3D, sim: FactorySim, bp: Dictionary, dynamic: bool) -> void:
	var a: Vector2 = bp["a"]
	var b: Vector2 = bp["b"]
	var along_y := absf((b - a).y) > absf((b - a).x)
	g.at(iso(a.x, a.y), along_y)
	var L := a.distance_to(b)
	var frame := Color("#56606a")
	if not dynamic:
		var nlegs := maxi(1, int(L / 0.5))
		for k in nlegs:
			var u := (k + 0.5) * L / nlegs
			g.box(u, -0.15, 0.0, 0.04, 0.04, BELT_Z - 0.03, frame.darkened(0.2), false)
		g.shadow(L * 0.5, 0.0, L, 0.3, 0.12)
		g.box(L * 0.5, -0.17, BELT_Z - 0.08, L, 0.04, 0.1, frame)
		g.box(L * 0.5, 0.0, BELT_Z - 0.04, L, 0.32, 0.04, MachineArt.RUBBER)
		if bool(bp["first"]):
			g.cyl_h(1, 0.0, 0.0, BELT_Z - 0.09, 0.045, 0.32, Color("#8a959f"), Color("#4f5962"))
		if bool(bp["last"]):
			g.cyl_h(1, L, 0.0, BELT_Z - 0.09, 0.045, 0.32, Color("#8a959f"), Color("#4f5962"))
		return
	if g.detail:
		# cleats moving with the real flow
		var ph := float(bp["phase"])
		var n := int(L / 0.18)
		for k2 in n:
			var u2 := fmod(float(k2) / n + ph * 2.0, 1.0) * L
			g.line(Vector3(u2, -0.14, BELT_Z), Vector3(u2, 0.14, BELT_Z), Color(1, 1, 1, 0.08), 1.5)
	# items on the belt (world frame)
	var axis := 1 if along_y else 0
	g.at(Vector2.ZERO, false)
	for q in bp["items"]:
		var w: Vector2 = q
		_art.products.draw_item(String(bp["res"]), sim.def["resources"], Vector3(w.x, w.y, BELT_Z), axis, ITEM_SCALE, true)
	# front rail (low, items stay visible)
	g.at(iso(a.x, a.y), along_y)
	g.box(L * 0.5, 0.17, BELT_Z - 0.08, L, 0.04, 0.12, frame.lightened(0.05))


func _station_ctx(sim: FactorySim, i: int) -> Dictionary:
	var d: Dictionary = sim.sdef(i)
	var st: Dictionary = sim.stations[i]
	var lv := int(st["level"])
	var in_res := ""
	var out_res := ""
	var ins := sim.station_inputs(i)
	var outs := sim.station_outputs(i)
	if ins.size() > 0:
		in_res = String(ins.keys()[0])
	if outs.size() > 0:
		out_res = String(outs.keys()[0])
	var in_fill := 0.0
	var out_fill := 0.0
	if in_res != "":
		in_fill = clampf(float(sim.buffers[in_res]) / maxf(1.0, sim.capacity(in_res)), 0.0, 1.0)
	if out_res != "":
		var cap := sim.supply_target_stock() if String(d["type"]) == "supply" else sim.capacity(out_res)
		out_fill = clampf(float(sim.buffers[out_res]) / maxf(1.0, cap), 0.0, 1.0)
	if out_res == "":
		out_res = in_res
	if in_res == "":
		in_res = out_res
	return {
		"ph": float(_phase[i]), "t": _time, "active": float(st["util"]) > 0.01, "util": float(st["util"]),
		"tier": EconomyRules.tier_index(lv, sim.econ), "level": lv, "base": Color(String(d.get("color", "#888888"))),
		"in_res": in_res, "out_res": out_res, "in_fill": in_fill, "out_fill": out_fill,
		"res_defs": sim.def["resources"], "status": String(st["status"]),
	}


func _draw_station(g: Iso3D, sim: FactorySim, i: int, dynamic: bool, cached_ctx: Dictionary, data_ctx: Dictionary = {}) -> void:
	var slot := _slot_of(i, sim)
	var p := world_pos(slot)
	g.at(p, _faces_y(i, sim))
	g.scale = MACHINE_SCALE
	var visual := String(sim.sdef(i).get("visual", ""))
	if not dynamic:
		# static picture: exactly the state its signature was computed from
		_art.draw(visual, cached_ctx if not cached_ctx.is_empty() else _station_ctx(sim, i), MachineArt.Pass.STATIC)
		g.scale = 1.0
		return
	var ctx: Dictionary = data_ctx if not data_ctx.is_empty() else _station_ctx(sim, i)
	_art.draw(visual, ctx, MachineArt.Pass.DYNAMIC)
	if visual == "supply" and bool(ctx["active"]):
		var t := fmod(_truck_t * 0.5, 1.0)
		_art.truck(Vector3(lerpf(-1.6, -0.15, clampf(t * 2.5, 0.0, 1.0)), 1.05, 0.0), 0, Color("#27ae60"), "log", sim.def["resources"], t < 0.7)
	if visual == "dock":
		var n := 1 + mini(int(ctx["tier"]), 2)
		for k in n:
			var tt := fmod(_truck_t + float(k) / float(n), 1.0)
			_art.truck(Vector3(lerpf(1.05, 2.4, tt), 0.3, 0.0), 0, Color("#c0392b"), String(ctx["in_res"]), sim.def["resources"], true, 1.0 - clampf((tt - 0.75) / 0.25, 0.0, 1.0))
	g.scale = 1.0
	if i == selected_station:
		g.at(p, false)
		var r := PAD_HALF + 0.08
		var pts := PackedVector2Array([g.p(-r, -r), g.p(r, -r), g.p(r, r), g.p(-r, r), g.p(-r, -r)])
		g.ci.draw_polyline(pts, Color(1, 1, 1, 0.55 + 0.35 * sin(_time * 5.0)), 4.0, true)


func _draw_overlay(sim: FactorySim, i: int) -> void:
	var p := world_pos(_slot_of(i, sim))
	var lv := int(sim.stations[i]["level"])
	_draw_label(p + Vector2(0, 88.0), "Lv %d" % lv, Color.WHITE, 20, Color(0, 0, 0, 0.55))
	_draw_status(p + Vector2(56.0, -140.0), String(sim.stations[i]["status"]), i)


func _draw_locked(p: Vector2, sim: FactorySim, i: int) -> void:
	var g := _g
	g.at(p, false)
	# blueprint pad: dashed outline + faint fill
	var r := PAD_HALF
	g.quad(Vector3(-r, -r, 0.01), Vector3(r, -r, 0.01), Vector3(r, r, 0.01), Vector3(-r, r, 0.01), Color(0.2, 0.45, 0.8, 0.18))
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	var corners := [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]
	for k in 4:
		var c0: Vector2 = corners[k]
		var c1: Vector2 = corners[(k + 1) % 4]
		for s in 8:
			var t0 := s / 8.0
			var t1 := t0 + 0.06
			var q0 := c0.lerp(c1, t0)
			var q1 := c0.lerp(c1, t1)
			g.ci.draw_line(g.p(q0.x, q0.y, 0.02), g.p(q1.x, q1.y, 0.02), Color(1, 1, 1, 0.45 + 0.4 * pulse), 3.0)


func _draw_locked_label(p: Vector2, sim: FactorySim, i: int) -> void:
	var can := sim.can_unlock(i)
	var col := Color("#2ecc71") if can else Color("#ecf0f1")
	_draw_label(p + Vector2(0, -34), Loc.t(String(sim.sdef(i)["name_key"])), Color.WHITE, 18, Color(0, 0, 0, 0.55))
	_draw_label(p + Vector2(0, -4), Loc.t("panel.unlock") + " " + BigNum.money(sim.unlock_cost(i)), col, 22, Color(0, 0, 0, 0.7))


func _draw_status(p: Vector2, status: String, i: int) -> void:
	var col: Color
	var txt := ""
	match status:
		"ok":
			return
		"manual":
			col = Color("#f39c12")
			txt = "TAP" if Loc.lang != "tr" else "DOKUN"
			p.y += sin(_time * 6.0 + i) * 4.0
		"starved":
			col = Color("#95a5a6")
			txt = "…"
		"blocked":
			col = Color("#e74c3c")
			txt = "!"
		"no_cash":
			col = Color("#e74c3c")
			txt = "$"
		"low_power":
			col = Color("#f1c40f")
			txt = "⚡" if _font.has_char(0x26A1) else "kW"
		_:
			return
	var w := maxf(34.0, _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 16.0)
	var r := Rect2(p - Vector2(w * 0.5, 16), Vector2(w, 30))
	_cv.draw_rect(r, col)
	_cv.draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 14), p + Vector2(6, 14), p + Vector2(0, 22)]), col)
	_cv.draw_string(_font, Vector2(r.position.x, p.y + 7), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)


func _draw_label(p: Vector2, txt: String, col: Color, size: int, bg: Color) -> void:
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 14.0
	_cv.draw_rect(Rect2(p - Vector2(w * 0.5, size * 0.75), Vector2(w, size * 1.3)), bg)
	_cv.draw_string(_font, Vector2(p.x - w * 0.5, p.y + size * 0.3), txt, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)


func _draw_effects() -> void:
	for e in _effects:
		var k := float(e["t"]) / float(e["life"])
		var pos: Vector2 = e["pos"]
		var col: Color = e["color"]
		match String(e["kind"]):
			"money":
				var c2 := Color(col.r, col.g, col.b, 1.0 - k)
				_cv.draw_string(_font, pos + Vector2(-60, -k * 60.0), String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 120, 26, c2)
			"ring":
				_cv.draw_arc(pos, 20.0 + k * 70.0, 0, TAU, 40, Color(col.r, col.g, col.b, 1.0 - k), 5.0 * (1.0 - k) + 1.0, true)
			"burst":
				for n in 12:
					var ang := n * TAU / 12.0
					var dv := Vector2(cos(ang), sin(ang) * 0.6)
					_cv.draw_line(pos + dv * (20.0 + k * 50.0), pos + dv * (30.0 + k * 90.0), Color(col.r, col.g, col.b, 1.0 - k), 4.0)


func _draw_pointer(p: Vector2) -> void:
	var bob := sin(_time * 5.0) * 10.0
	var tip := p + Vector2(0, -120 + bob)
	_cv.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-18, -26), tip + Vector2(18, -26)]), Color("#f1c40f"))
	_cv.draw_rect(Rect2(tip + Vector2(-7, -56), Vector2(14, 31)), Color("#f1c40f"))


# ---------------------------------------------------------------- input

func station_at(world: Vector2) -> int:
	var sim := Game.sim
	var best := -1
	var best_d := 90.0
	var next_locked := sim.next_locked_index()
	for i in sim.station_count():
		if not sim.stations[i]["unlocked"] and i != next_locked:
			continue
		var c := world_pos(_slot_of(i, sim)) + Vector2(0, -30)
		var dd := c.distance_to(world)
		if dd < best_d:
			best_d = dd
			best = i
	return best


func _screen_to_world(screen: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_drag_start = event.position
				_dragging = false
			elif _touches.size() == 2:
				var v: Array = _touches.values()
				_pinch_dist = (v[0] as Vector2).distance_to(v[1])
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and not _dragging:
				var idx := station_at(_screen_to_world(event.position))
				if idx >= 0:
					station_tapped.emit(idx)
					get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 1:
			if event.position.distance_to(_drag_start) > 18.0:
				_dragging = true
			if _dragging:
				camera.position -= event.relative / camera.zoom
		elif _touches.size() == 2:
			var v2: Array = _touches.values()
			var dist := (v2[0] as Vector2).distance_to(v2[1])
			if _pinch_dist > 0.0:
				_zoom_by(dist / _pinch_dist)
			_pinch_dist = dist
			_dragging = true
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.1)
	elif event is InputEventMagnifyGesture:
		_zoom_by(event.factor)
	elif event is InputEventPanGesture:
		camera.position += event.delta * 8.0 / camera.zoom


func _zoom_by(f: float) -> void:
	var z := clampf(camera.zoom.x * f, 0.7, 3.2)
	camera.zoom = Vector2(z, z)


func _clamp_camera() -> void:
	var b := bounds()
	camera.position = camera.position.clamp(b.position, b.end)


func focus_station(i: int) -> void:
	var tw := create_tween()
	tw.tween_property(camera, "position", world_pos(_slot_of(i, Game.sim)) + Vector2(0, 120), 0.35).set_trans(Tween.TRANS_SINE)


## Static floor, redrawn only when needed (cheap per frame).
## Polished concrete slabs with seams, painted walkway lines, corrugated steel
## walls with columns and windows.
class FloorLayer:
	extends Node2D
	var view: FactoryView

	func _draw() -> void:
		var theme: Dictionary = Game.sim.def.get("theme", {})
		var c1 := Color(String(theme.get("floor", "#bdb8ad")))
		var c2 := Color(String(theme.get("floor_alt", "#b7b2a6")))
		var g := Iso3D.new(self)
		g.at(Vector2.ZERO, false)
		for gx in range(-3, 24):
			for gy in range(-3, 19):
				var k := (gx * 7 + gy * 13) % 5
				var col := c1 if (gx + gy) % 2 == 0 else c2
				col = col.lightened(0.012 * k)
				g.quad(Vector3(gx - 0.5, gy - 0.5, 0), Vector3(gx + 0.5, gy - 0.5, 0), Vector3(gx + 0.5, gy + 0.5, 0), Vector3(gx - 0.5, gy + 0.5, 0), col)
				draw_line(g.p(gx - 0.5, gy - 0.5), g.p(gx + 0.5, gy - 0.5), Color(0, 0, 0, 0.06), 1.0)
				draw_line(g.p(gx - 0.5, gy - 0.5), g.p(gx - 0.5, gy + 0.5), Color(0, 0, 0, 0.06), 1.0)
		# walls
		var wall := Color("#8f9aa4")
		var h := 2.2
		g.quad(Vector3(-3.5, -3.5, 0), Vector3(19.5, -3.5, 0), Vector3(19.5, -3.5, h), Vector3(-3.5, -3.5, h), wall.darkened(0.12))
		g.quad(Vector3(-3.5, -3.5, 0), Vector3(-3.5, 15.5, 0), Vector3(-3.5, 15.5, h), Vector3(-3.5, -3.5, h), wall)
		for u in range(-3, 20):
			draw_line(g.p(u - 0.5, -3.5, 0.0), g.p(u - 0.5, -3.5, h), Color(0, 0, 0, 0.12), 1.5)
			draw_line(g.p(u, -3.5, 0.0), g.p(u, -3.5, h), Color(1, 1, 1, 0.06), 1.0)
		for v in range(-3, 16):
			draw_line(g.p(-3.5, v - 0.5, 0.0), g.p(-3.5, v - 0.5, h), Color(0, 0, 0, 0.1), 1.5)
		# steel columns and window bands
		for u2 in range(-3, 20, 4):
			g.box(float(u2), -3.4, 0.0, 0.2, 0.2, h, Color("#4f5b66"))
			g.quad(Vector3(u2 + 0.4, -3.49, 1.35), Vector3(u2 + 3.6, -3.49, 1.35), Vector3(u2 + 3.6, -3.49, 1.85), Vector3(u2 + 0.4, -3.49, 1.85), Color("#a9cce3"))
		for v2 in range(-3, 16, 4):
			g.box(-3.4, float(v2), 0.0, 0.2, 0.2, h, Color("#4f5b66"))
			g.quad(Vector3(-3.49, v2 + 0.4, 1.35), Vector3(-3.49, v2 + 3.6, 1.35), Vector3(-3.49, v2 + 3.6, 1.85), Vector3(-3.49, v2 + 0.4, 1.85), Color("#bcd8ea"))
		# wall base kick plate
		g.quad(Vector3(-3.5, -3.49, 0), Vector3(19.5, -3.49, 0), Vector3(19.5, -3.49, 0.18), Vector3(-3.5, -3.49, 0.18), Color("#5b6670"))
		g.quad(Vector3(-3.49, -3.5, 0), Vector3(-3.49, 15.5, 0), Vector3(-3.49, 15.5, 0.18), Vector3(-3.49, -3.5, 0.18), Color("#66717b"))
