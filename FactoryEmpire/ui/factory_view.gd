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
			add_effect(world_pos(sim.dock_index()) + Vector2(0, -110), "money", "+" + BigNum.money(gained), Color("#2ecc71"))
	for e in _effects:
		e["t"] = float(e["t"]) + delta
	_effects = _effects.filter(func(e): return float(e["t"]) < float(e["life"]))
	_clamp_camera()
	queue_redraw()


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

func _draw() -> void:
	var sim := Game.sim
	var end_idx := sim.end_station_index()
	var next_locked := sim.next_locked_index()
	_draw_belts(sim, end_idx)
	# draw back-to-front (stations are already ordered by depth)
	for i in sim.station_count():
		var visual_slot := _slot_of(i, sim)
		if visual_slot < 0:
			continue
		var p := world_pos(visual_slot)
		var st: Dictionary = sim.stations[i]
		if not st["unlocked"]:
			if i == next_locked:
				_draw_locked(p, sim, i)
			continue
		_draw_station(p, sim, i)
	_draw_effects()
	if highlight_station >= 0:
		_draw_pointer(world_pos(_slot_of(highlight_station, sim)))


## Visual slot of a station: process stations keep their grid slot, the dock
## always sits at the last slot of the line.
func _slot_of(i: int, sim: FactorySim) -> int:
	if i == sim.dock_index():
		return dock_slot()
	return i


func _belt_path(sim: FactorySim, from_i: int, end_idx: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(world_pos(from_i))
	if from_i == end_idx:
		# product line runs through empty slots to the dock
		for k in range(from_i + 1, dock_slot() + 1):
			pts.append(world_pos(k))
	else:
		pts.append(world_pos(from_i + 1))
	return pts


func _draw_belts(sim: FactorySim, end_idx: int) -> void:
	for i in range(0, end_idx + 1):
		var pts := _belt_path(sim, i, end_idx)
		var res := String(sim.station_outputs(i).keys()[0])
		var downstream := sim.dock_index() if i == end_idx else i + 1
		_draw_belt(pts, sim, res, downstream)


func _draw_belt(pts: PackedVector2Array, sim: FactorySim, res: String, downstream: int) -> void:
	# frame
	draw_polyline(pts, Color("#2c3e50"), 30.0, true)
	draw_polyline(pts, Color("#5d6d7e"), 22.0, true)
	var total := 0.0
	var seglen := []
	for k in range(pts.size() - 1):
		var l := pts[k].distance_to(pts[k + 1])
		seglen.append(l)
		total += l
	if total <= 0.0:
		return
	# rollers / moving stripes
	var phase := float(_belt_phase[downstream])
	var stripes := int(total / 26.0)
	for s in stripes:
		var t := fmod(float(s) / float(stripes) + phase, 1.0)
		var info := _along(pts, seglen, total, t)
		var pos: Vector2 = info[0]
		var dir: Vector2 = info[1]
		var n := Vector2(-dir.y, dir.x) * 9.0
		draw_line(pos - n, pos + n, Color("#46525e"), 2.0)
	# items: count follows the real buffer fill level
	var fill := clampf(float(sim.buffers[res]) / maxf(1.0, sim.capacity(res)), 0.0, 1.0)
	var flowing := float(sim.stations[downstream]["util"]) > 0.01
	var n_items := int(round(fill * float(MAX_BELT_ITEMS)))
	if flowing:
		n_items = maxi(n_items, 3)
	if low_perf:
		n_items = mini(n_items, 4)
	var col := Color(String(sim.def["resources"][res].get("color", "#cccccc")))
	for k in n_items:
		var t2: float
		if flowing:
			t2 = fmod(float(k) / float(maxi(n_items, 1)) + phase, 1.0)
		else:
			# stalled: items pile up toward the consumer end
			t2 = 1.0 - (float(k) + 0.5) / float(MAX_BELT_ITEMS + 1)
		var p: Vector2 = _along(pts, seglen, total, t2)[0]
		_draw_cube(p + Vector2(0, -4), 8.0, 8.0, col)


func _along(pts: PackedVector2Array, seglen: Array, total: float, t: float) -> Array:
	var d := t * total
	for k in seglen.size():
		var l: float = seglen[k]
		if d <= l or k == seglen.size() - 1:
			var dir := (pts[k + 1] - pts[k]).normalized()
			return [pts[k].lerp(pts[k + 1], clampf(d / maxf(l, 0.001), 0.0, 1.0)), dir]
		d -= l
	return [pts[0], Vector2.RIGHT]


func _draw_cube(c: Vector2, a: float, h: float, col: Color) -> void:
	_draw_box(c, a, h, col)


## Iso box: c = ground center, a = half width of footprint, h = height.
func _draw_box(c: Vector2, a: float, h: float, col: Color) -> void:
	var top := PackedVector2Array([c + Vector2(0, -h - a * 0.5), c + Vector2(a, -h), c + Vector2(0, -h + a * 0.5), c + Vector2(-a, -h)])
	var left := PackedVector2Array([c + Vector2(-a, -h), c + Vector2(0, -h + a * 0.5), c + Vector2(0, a * 0.5), c + Vector2(-a, 0)])
	var right := PackedVector2Array([c + Vector2(0, -h + a * 0.5), c + Vector2(a, -h), c + Vector2(a, 0), c + Vector2(0, a * 0.5)])
	draw_colored_polygon(left, col.darkened(0.15))
	draw_colored_polygon(right, col.darkened(0.35))
	draw_colored_polygon(top, col.lightened(0.18))


func _draw_shadow(c: Vector2, a: float) -> void:
	draw_set_transform(c + Vector2(6, 6), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, a * 1.25, Color(0, 0, 0, 0.18))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ellipse(c: Vector2, r: float, col: Color, squash: float = 0.5) -> void:
	draw_set_transform(c, 0.0, Vector2(1.0, squash))
	draw_circle(Vector2.ZERO, r, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_station(p: Vector2, sim: FactorySim, i: int) -> void:
	var d: Dictionary = sim.sdef(i)
	var st: Dictionary = sim.stations[i]
	var lv := int(st["level"])
	var tier := EconomyRules.tier_index(lv, sim.econ)
	var base := Color(String(d.get("color", "#888888")))
	var trim: Color = TIER_TRIM[tier]
	var a := 46.0 + tier * 4.0
	var h := 34.0 + tier * 5.0
	var ph := float(_phase[i])
	var active := float(st["util"]) > 0.01
	_draw_shadow(p, a)
	# plinth with tier-coloured trim
	_draw_box(p, a + 6.0, 8.0, trim)
	var body := p + Vector2(0, -8)
	match String(d.get("visual", "")):
		"supply":
			_draw_supply(body, a, h, base, ph, active)
		"dock":
			_draw_dock(body, a, h, base, sim, i)
		_:
			_draw_box(body, a, h, base)
			_draw_machine_top(body + Vector2(0, -h), String(d.get("visual", "")), a, ph, active, trim, tier)
	# automation level lights (tier >= automatic)
	if tier >= 3:
		var blink := 0.5 + 0.5 * sin(_time * 4.0 + i)
		draw_circle(body + Vector2(-a * 0.55, -h * 0.45), 4.0, Color(0.2, 1.0, 0.4, 0.4 + 0.6 * blink))
		draw_circle(body + Vector2(a * 0.55, -h * 0.45), 4.0, Color(0.2, 1.0, 0.4, 0.4 + 0.6 * (1.0 - blink)))
	if tier >= 5:
		draw_arc(body + Vector2(0, -h - 10), a * 0.9, 0, TAU, 32, Color(1, 0.85, 0.3, 0.35 + 0.2 * sin(_time * 2.0)), 3.0, true)
	if i == selected_station:
		draw_arc(p, a + 16.0, 0, TAU, 40, Color(1, 1, 1, 0.8), 3.0, true)
	_draw_label(p + Vector2(0, a * 0.5 + 26.0), "Lv %d" % lv, Color.WHITE, 20, Color(0, 0, 0, 0.55))
	_draw_status(p + Vector2(a * 0.75, -h - 52.0), String(st["status"]), i)


func _draw_machine_top(c: Vector2, visual: String, a: float, ph: float, active: bool, trim: Color, tier: int) -> void:
	match visual:
		"saw":
			# rotating circular blade
			var r := a * 0.55
			_draw_ellipse(c + Vector2(0, -3), r + 3, Color("#34495e"))
			_draw_ellipse(c + Vector2(0, -4), r, Color("#d5dbdb"))
			for k in 8:
				var ang := ph * TAU * 2.0 + k * TAU / 8.0
				var dv := Vector2(cos(ang), sin(ang) * 0.5)
				draw_line(c + Vector2(0, -4) + dv * r * 0.3, c + Vector2(0, -4) + dv * r, Color("#7f8c8d"), 3.0)
			draw_circle(c + Vector2(0, -4), 5, Color("#2c3e50"))
			if active and not low_perf:
				for k in 3:
					var t := fmod(ph * 3.0 + k / 3.0, 1.0)
					draw_circle(c + Vector2(r * 0.9 + t * 20.0, -6 - t * 22.0), 3.0 * (1.0 - t), Color(0.95, 0.85, 0.6, 1.0 - t))
		"planer":
			var rr := 12.0
			var rc := c + Vector2(0, -rr)
			draw_line(rc + Vector2(-a * 0.6, a * 0.3), rc + Vector2(a * 0.6, -a * 0.3), Color("#5d6d7e"), rr * 2.0)
			for k in 4:
				var t2 := fmod(ph * 2.0 + k / 4.0, 1.0)
				var q := rc + Vector2(-a * 0.6, a * 0.3).lerp(Vector2(a * 0.6, -a * 0.3), t2)
				draw_line(q + Vector2(0, -rr), q + Vector2(0, rr), Color("#aab7b8"), 3.0)
		"cnc":
			# gantry with a moving spindle head
			draw_line(c + Vector2(-a * 0.7, 0), c + Vector2(-a * 0.7, -34), trim, 6.0)
			draw_line(c + Vector2(a * 0.7, 0), c + Vector2(a * 0.7, -34), trim, 6.0)
			draw_line(c + Vector2(-a * 0.7, -34), c + Vector2(a * 0.7, -34), trim.darkened(0.2), 7.0)
			var hx := sin(ph * TAU) * a * 0.55
			draw_rect(Rect2(c + Vector2(hx - 8, -40), Vector2(16, 26)), Color("#ecf0f1"))
			draw_line(c + Vector2(hx, -14), c + Vector2(hx, -4), Color("#2c3e50"), 3.0)
			if active and not low_perf:
				for k in 3:
					var ang2 := randf() * TAU
					draw_line(c + Vector2(hx, -4), c + Vector2(hx, -4) + Vector2(cos(ang2), sin(ang2) * 0.5) * 12.0, Color(1, 0.8, 0.2), 2.0)
		"assembly":
			# two-segment robot arm
			var base_p := c + Vector2(0, -6)
			draw_circle(base_p, 10, Color("#2c3e50"))
			var a1 := -PI / 2 + sin(ph * TAU) * 0.7
			var j1 := base_p + Vector2(cos(a1), sin(a1)) * 34.0
			var a2 := a1 + 1.2 + sin(ph * TAU * 2.0) * 0.6
			var j2 := j1 + Vector2(cos(a2), sin(a2)) * 26.0
			draw_line(base_p, j1, Color("#f39c12"), 9.0)
			draw_line(j1, j2, Color("#f5b041"), 7.0)
			draw_circle(j1, 6, Color("#2c3e50"))
			draw_line(j2 + Vector2(-6, 0), j2 + Vector2(-6, 8), Color("#2c3e50"), 3.0)
			draw_line(j2 + Vector2(6, 0), j2 + Vector2(6, 8), Color("#2c3e50"), 3.0)
		"paint":
			_draw_box(c, a * 0.6, 26.0, Color("#d0ece7"))
			if active:
				var n := 3 if low_perf else 7
				for k in n:
					var t3 := fmod(ph * 1.5 + k / float(n), 1.0)
					draw_circle(c + Vector2(-a * 0.2 + t3 * a * 0.5, -30 - t3 * 30.0), 4.0 + 8.0 * t3, Color(0.3, 0.8, 0.7, 0.45 * (1.0 - t3)))
		"packer":
			var py := -10.0 - absf(sin(ph * TAU)) * 22.0
			draw_line(c + Vector2(0, -48), c + Vector2(0, py), Color("#7f8c8d"), 6.0)
			draw_rect(Rect2(c + Vector2(-16, py - 4), Vector2(32, 8)), Color("#34495e"))
			_draw_box(c + Vector2(-a * 0.45, a * 0.1), 12.0, 14.0, Color("#c8a165"))
			_draw_box(c + Vector2(a * 0.45, -a * 0.1), 12.0, 14.0, Color("#c8a165"))
		_:
			draw_circle(c + Vector2(0, -10), 12, trim)
	# chimney smoke for running machines (tier >= industrial)
	if active and tier >= 2 and not low_perf:
		for k in 3:
			var t4 := fmod(ph * 0.6 + k / 3.0, 1.0)
			draw_circle(c + Vector2(-a * 0.6 + t4 * 10.0, -20 - t4 * 40.0), 5.0 + 9.0 * t4, Color(0.85, 0.85, 0.85, 0.35 * (1.0 - t4)))


func _draw_supply(c: Vector2, a: float, h: float, base: Color, ph: float, active: bool) -> void:
	# log yard: stacked logs + a truck cycling in
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -a * 0.5), c + Vector2(a, 0), c + Vector2(0, a * 0.5), c + Vector2(-a, 0)]), base.darkened(0.2))
	for row in 3:
		for k in 3 - row:
			var lp := c + Vector2(-20 + k * 20 + row * 10, -8 - row * 13)
			draw_line(lp + Vector2(-12, 6), lp + Vector2(12, -6), Color("#6e3b14"), 12.0)
			_draw_ellipse(lp + Vector2(12, -6), 6.0, Color("#d4a76a"), 1.0)
	var t := fmod(ph * 0.25, 1.0)
	if active:
		var tp := c + Vector2(a * 1.4, -a * 0.7).lerp(Vector2(a * 0.5, -a * 0.25), clampf(t * 2.0, 0.0, 1.0))
		_draw_truck(tp, Color("#27ae60"))


func _draw_dock(c: Vector2, a: float, h: float, base: Color, sim: FactorySim, i: int) -> void:
	_draw_box(c, a, h * 0.5, base)
	# roof + door
	_draw_box(c + Vector2(-a * 0.35, -a * 0.2), a * 0.55, h, base.lightened(0.1))
	# trucks leaving; more trucks at higher tiers (logistics capacity)
	var tier := EconomyRules.tier_index(int(sim.stations[i]["level"]), sim.econ)
	var n := 1 + mini(tier, 2)
	var col := Color("#c0392b")
	for k in n:
		var t := fmod(_truck_t + float(k) / float(n), 1.0)
		var start := c + Vector2(a * 0.6, a * 0.3)
		var target := c + Vector2(a * 3.2, a * 1.6)
		var tp := start.lerp(target, t)
		var alpha := 1.0 - clampf((t - 0.8) / 0.2, 0.0, 1.0)
		_draw_truck(tp, Color(col.r, col.g, col.b, alpha))


func _draw_truck(p: Vector2, col: Color) -> void:
	_draw_box(p, 14.0, 18.0, Color(0.85, 0.85, 0.85, col.a))
	_draw_box(p + Vector2(16, 8), 9.0, 14.0, col)
	draw_circle(p + Vector2(-8, 6), 4, Color(0.1, 0.1, 0.1, col.a))
	draw_circle(p + Vector2(18, 14), 4, Color(0.1, 0.1, 0.1, col.a))


func _draw_locked(p: Vector2, sim: FactorySim, i: int) -> void:
	var a := 46.0
	var pts := PackedVector2Array([p + Vector2(0, -a * 0.5), p + Vector2(a, 0), p + Vector2(0, a * 0.5), p + Vector2(-a, 0), p + Vector2(0, -a * 0.5)])
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	draw_polyline(pts, Color(1, 1, 1, 0.4 + 0.4 * pulse), 3.0, true)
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
	draw_rect(r, col)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 14), p + Vector2(6, 14), p + Vector2(0, 22)]), col)
	draw_string(_font, Vector2(r.position.x, p.y + 7), txt, HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)


func _draw_label(p: Vector2, txt: String, col: Color, size: int, bg: Color) -> void:
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 14.0
	draw_rect(Rect2(p - Vector2(w * 0.5, size * 0.75), Vector2(w, size * 1.3)), bg)
	draw_string(_font, Vector2(p.x - w * 0.5, p.y + size * 0.3), txt, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)


func _draw_effects() -> void:
	for e in _effects:
		var k := float(e["t"]) / float(e["life"])
		var pos: Vector2 = e["pos"]
		var col: Color = e["color"]
		match String(e["kind"]):
			"money":
				var c2 := Color(col.r, col.g, col.b, 1.0 - k)
				draw_string(_font, pos + Vector2(-60, -k * 60.0), String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 120, 26, c2)
			"ring":
				draw_arc(pos, 20.0 + k * 70.0, 0, TAU, 40, Color(col.r, col.g, col.b, 1.0 - k), 5.0 * (1.0 - k) + 1.0, true)
			"burst":
				for n in 12:
					var ang := n * TAU / 12.0
					var dv := Vector2(cos(ang), sin(ang) * 0.6)
					draw_line(pos + dv * (20.0 + k * 50.0), pos + dv * (30.0 + k * 90.0), Color(col.r, col.g, col.b, 1.0 - k), 4.0)


func _draw_pointer(p: Vector2) -> void:
	var bob := sin(_time * 5.0) * 10.0
	var tip := p + Vector2(0, -120 + bob)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-18, -26), tip + Vector2(18, -26)]), Color("#f1c40f"))
	draw_rect(Rect2(tip + Vector2(-7, -56), Vector2(14, 31)), Color("#f1c40f"))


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
class FloorLayer:
	extends Node2D
	var view: FactoryView

	func _draw() -> void:
		var theme: Dictionary = Game.sim.def.get("theme", {})
		var c1 := Color(String(theme.get("floor", "#d9c9a8")))
		var c2 := Color(String(theme.get("floor_alt", "#cfbd98")))
		for gx in range(-3, 20):
			for gy in range(-3, 16):
				var p := FactoryView.iso(gx, gy)
				var pts := PackedVector2Array([p + Vector2(0, -FactoryView.TILE_H), p + Vector2(FactoryView.TILE_W, 0), p + Vector2(0, FactoryView.TILE_H), p + Vector2(-FactoryView.TILE_W, 0)])
				draw_colored_polygon(pts, c1 if (gx + gy) % 2 == 0 else c2)
		# factory walls (back edges)
		var wall := Color("#8e9aa6")
		var a := FactoryView.iso(-3, -3)
		var b := FactoryView.iso(20, -3)
		var c := FactoryView.iso(-3, 16)
		draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, -60), a + Vector2(0, -60)]), wall.darkened(0.25))
		draw_colored_polygon(PackedVector2Array([a, c, c + Vector2(0, -60), a + Vector2(0, -60)]), wall)
		for k in range(0, 23, 3):
			var wp := FactoryView.iso(-3 + k, -3)
			draw_rect(Rect2(wp + Vector2(-14, -48), Vector2(28, 22)), Color("#aed6f1"))
