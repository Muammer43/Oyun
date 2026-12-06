class_name MachineArt
extends RefCounted
## Procedural industrial machine models drawn with Iso3D.
##
## Local frame: +u is the direction products leave the machine, inputs enter
## from the -v side. Footprint roughly u in [-0.8, 0.8], v in [-0.7, 0.7]
## tiles. Animations are driven only by ctx values read from the simulation
## (phase advances with real utilisation, fills follow real buffers).
##
## Two-pass drawing for performance: the STATIC pass draws everything that
## does not move (cached by the view, redrawn only when its signature
## changes); the DYNAMIC pass draws moving parts every frame on a layer just
## above it. A static part that must cover a moving part (guards, glass,
## posts) is drawn in both passes ("occluder").
##
## ctx keys: ph (anim phase), t (time), active, util, tier, base (Color),
## in_fill / out_fill (0..1 buffer levels), in_res / out_res (resource ids),
## res_defs (resource dictionary), level, status.

const STEEL := Color("#7b8794")
const STEEL_DARK := Color("#4a535c")
const RUBBER := Color("#2b2f33")
const SAFETY := Color("#f1c40f")
const CONCRETE := Color("#a9aaa6")
const WOOD := Color("#b07a43")
const BARK := Color("#5a3a1e")
const END_GRAIN := Color("#e0b67c")
const ROBOT := Color("#f08c1a")
const GLASS := Color(0.75, 0.9, 1.0, 0.22)

enum Pass { STATIC, DYNAMIC, BOTH }

var g: Iso3D
var products: ProductArt
var S := true        # draw static parts in this pass
var D := true        # draw moving parts in this pass


func _init(painter: Iso3D) -> void:
	g = painter
	products = ProductArt.new(painter)


static func housing_color(base: Color, tier: int) -> Color:
	# industrial paint: station colour toned down, cleaner on higher tiers
	var c := base.lerp(Color("#8a9097"), 0.35 - 0.05 * tier)
	if tier >= 5:
		c = c.darkened(0.35)
	return c


static func frame_color(tier: int) -> Color:
	return [Color("#5c5047"), Color("#69737d"), STEEL, Color("#8e99a4"), Color("#aab4bd"), Color("#3b4148")][clampi(tier, 0, 5)]


## Everything that changes the static picture of a station (the view
## redraws the cached static layer only when this changes).
static func static_signature(visual: String, ctx: Dictionary) -> String:
	var sig := "%s|%d|%s|%s" % [visual, int(ctx["tier"]), String(ctx["in_res"]), String(ctx["out_res"])]
	match visual:
		"supply":
			sig += "|%d" % int(round(float(ctx["out_fill"]) * 3.0))
		"packer":
			sig += "|%d" % int(round(float(ctx["out_fill"]) * 6.0))
		"dock":
			sig += "|%d" % int(round(float(ctx["in_fill"]) * 4.0))
		"cnc", "assembly":
			sig += "|%s" % str(bool(ctx["active"]))
	if int(ctx["tier"]) >= 3:
		sig += "|" + String(ctx.get("status", ""))
	return sig


func draw(visual: String, ctx: Dictionary, pass_kind: int = Pass.BOTH) -> void:
	S = pass_kind != Pass.DYNAMIC
	D = pass_kind != Pass.STATIC
	if S:
		_pad(ctx)
	match visual:
		"supply":
			_log_yard(ctx)
		"saw":
			_sawmill(ctx)
		"planer":
			_planer(ctx)
		"cnc":
			_cnc(ctx)
		"assembly":
			_assembly(ctx)
		"paint":
			_paint_booth(ctx)
		"packer":
			_packer(ctx)
		"dock":
			_dock(ctx)
		_:
			if S:
				_generic(ctx)
	_tier_extras(visual, ctx)
	S = true
	D = true


# ------------------------------------------------------------------ common

func _pad(ctx: Dictionary) -> void:
	var tier := int(ctx["tier"])
	g.shadow(0.0, 0.0, 1.75, 1.55, 0.18)
	g.box(0.0, 0.0, 0.0, 1.75, 1.55, 0.05, CONCRETE.darkened(0.05 if tier < 2 else 0.0))
	if tier >= 2 and g.detail:
		# painted safety border on the floor
		var y := Color(SAFETY.r, SAFETY.g, SAFETY.b, 0.9)
		g.quad(Vector3(-0.86, -0.76, 0.051), Vector3(0.86, -0.76, 0.051), Vector3(0.86, -0.71, 0.051), Vector3(-0.86, -0.71, 0.051), y)
		g.quad(Vector3(-0.86, -0.76, 0.051), Vector3(-0.81, -0.76, 0.051), Vector3(-0.81, 0.76, 0.051), Vector3(-0.86, 0.76, 0.051), y)
		g.quad(Vector3(0.81, -0.76, 0.051), Vector3(0.86, -0.76, 0.051), Vector3(0.86, 0.76, 0.051), Vector3(0.81, 0.76, 0.051), y)
		g.quad(Vector3(-0.86, 0.71, 0.051), Vector3(0.86, 0.71, 0.051), Vector3(0.86, 0.76, 0.051), Vector3(-0.86, 0.76, 0.051), y)


## Roller table rollers: static rollers, turning marks in the dynamic pass.
func _rollers(u0: float, u1: float, v: float, z: float, width: float, ph: float, n: int) -> void:
	for k in n:
		var u := lerpf(u0, u1, (k + 0.5) / n)
		if S:
			g.cyl_h(1, u, v, z, 0.035, width, Color("#b9c2ca"), Color("#5f6a74"))
		if D and g.detail:
			var a := fmod(ph * 4.0 + k * 0.37, 1.0) * TAU
			var q := Vector3(u + cos(a) * 0.03, v + width * 0.5, z + 0.035 + sin(a) * 0.03)
			g.line(q, q + Vector3(0, -0.04, 0), Color(0.2, 0.2, 0.2, 0.7), 1.5)


func _control_box(u: float, v: float, z: float, ctx: Dictionary) -> void:
	var tier := int(ctx["tier"])
	var vv := v + 0.041
	if S:
		g.box(u, v, z, 0.16, 0.08, 0.26, Color("#d5d8dc") if tier < 4 else Color("#2c3e50"))
		if tier < 4:
			g.ci.draw_circle(g.p(u + 0.03, vv, z + 0.18), 3.0, Color("#c0392b"))
			g.ci.draw_circle(g.p(u, vv, z + 0.09), 4.0, Color("#e74c3c"))
	if D:
		if tier >= 4:
			g.panel_v(u, vv, z + 0.1, 0.12, 0.12, Color(0.2, 0.8, 1.0, 0.55 + 0.3 * sin(float(ctx["t"]) * 3.0)))
		else:
			g.ci.draw_circle(g.p(u - 0.03, vv, z + 0.18), 3.0, Color("#27ae60") if bool(ctx["active"]) else Color("#555"))


func _particles(origin: Vector3, dir: Vector3, n: int, ph: float, col: Color, size: float, spread: float = 0.15) -> void:
	if not D:
		return
	if not g.detail:
		n = mini(n, 2)
	for k in n:
		var t := fmod(ph * 2.3 + float(k) / n, 1.0)
		var j := sin(k * 12.9898) * spread
		var pos := origin + dir * t + Vector3(j * t, -j * t, 0.0)
		var c := Color(col.r, col.g, col.b, col.a * (1.0 - t))
		g.ci.draw_circle(g.p(pos.x, pos.y, pos.z - 0.15 * t * t), size * (0.6 + t), c)


func _motor(u: float, v: float, z: float, axis: int, col: Color) -> void:
	if not S:
		return
	g.cyl_h(axis, u, v, z, 0.07, 0.2, col, col.darkened(0.3))
	if g.detail:
		# cooling fins
		for k in 4:
			var o := -0.07 + k * 0.045
			if axis == 0:
				g.line(Vector3(u + o, v - 0.07, z + 0.14), Vector3(u + o, v + 0.07, z + 0.14), col.darkened(0.35), 1.2)
			else:
				g.line(Vector3(u - 0.07, v + o, z + 0.14), Vector3(u + 0.07, v + o, z + 0.14), col.darkened(0.35), 1.2)


# ------------------------------------------------------------------ log yard

func _log_yard(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var fill := float(ctx["out_fill"])
	var mast := Vector3(0.48, 0.42, 0.07)
	if S:
		# gravel bed and fence posts at the back
		g.box(0.0, 0.0, 0.05, 1.6, 1.4, 0.02, Color("#8d7f6a"), false)
		if g.detail:
			for k in 7:
				var u := -0.78 + k * 0.26
				g.box(u, -0.68, 0.05, 0.04, 0.04, 0.28, Color("#6e5a43"))
			g.line(Vector3(-0.78, -0.68, 0.3), Vector3(0.78, -0.68, 0.3), Color("#6e5a43"), 2.0)
			g.line(Vector3(-0.78, -0.68, 0.18), Vector3(0.78, -0.68, 0.18), Color("#6e5a43"), 2.0)
		# log stacks: size follows the real raw stock
		var rows := 1 + int(round(fill * 3.0))
		for stack in 2:
			var sv := -0.32 + stack * 0.5
			for row in rows:
				var count := 4 - row
				for k2 in count:
					var u2 := -0.5 + 0.11 * row + k2 * 0.2
					g.cyl_h(1, u2 - 0.1, sv, 0.07 + row * 0.165, 0.085, 0.42 - 0.02 * row, BARK, END_GRAIN)
		# crane mast
		g.cyl_z(mast.x, mast.y, mast.z, 0.07, 0.62, Color("#e0a526"))
	if D:
		# grapple crane boom carrying a log to the infeed
		var yaw := -1.9 + sin(ph * 0.9) * 0.9
		var tip := Vector3(mast.x + cos(yaw) * 0.62, mast.y + sin(yaw) * 0.62, 0.82)
		g.line(Vector3(mast.x, mast.y, 0.69), tip, Color("#2d2d2d"), 7.0)
		g.line(Vector3(mast.x, mast.y, 0.69), tip, Color("#f0b429"), 5.0)
		var hang := 0.38 + 0.12 * sin(ph * 1.8)
		g.line(tip, tip + Vector3(0, 0, -hang + 0.06), Color("#333"), 1.5)
		if bool(ctx["active"]):
			g.cyl_h(0, tip.x, tip.y, 0.82 - hang - 0.08, 0.06, 0.34, BARK, END_GRAIN)
		g.box(mast.x, mast.y, 0.66, 0.16, 0.16, 0.1, Color("#c8891b"))


# ------------------------------------------------------------------ sawmill

func _sawmill(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var frame := frame_color(tier)
	var house := housing_color(Color(ctx["base"]), tier)
	var active := bool(ctx["active"])
	if S:
		# infeed roller table from the -v side, turning toward +u
		g.box(-0.42, -0.1, 0.05, 0.62, 0.42, 0.26, frame)
	_rollers(-0.68, -0.16, -0.1, 0.31, 0.38, ph, 5)
	var bc := Vector3(-0.12, -0.1, 0.42)
	var r := 0.26
	if D:
		# log being fed
		if active or float(ctx["in_fill"]) > 0.05:
			var lu := -0.55 + fmod(ph * 0.5, 1.0) * 0.25
			g.cyl_h(0, lu, -0.1, 0.38, 0.08, 0.36, BARK, END_GRAIN)
		# blade: vertical disc in the u-z plane, spinning teeth
		var disc := PackedVector2Array()
		for k in 24:
			var a := TAU * k / 24.0
			var rr := r * (1.0 if k % 2 == 0 else 0.93)
			disc.append(g.p(bc.x + cos(a + ph * 6.0) * rr, bc.y, bc.z + sin(a + ph * 6.0) * rr))
		g.poly(disc, Color("#c9d1d8"))
		if g.detail:
			g.ci.draw_polyline(disc + PackedVector2Array([disc[0]]), Color("#6c7a86"), 1.2, true)
			for k2 in 3:
				var a2 := ph * 6.0 + k2 * TAU / 3.0
				g.line(bc, bc + Vector3(cos(a2) * r * 0.8, 0, sin(a2) * r * 0.8), Color(0.55, 0.6, 0.65, 0.8), 2.0)
		g.ci.draw_circle(g.p(bc.x, bc.y, bc.z), 5.0, Color("#2c3e50"))
		# blade guard (occluder: covers the top of the blade)
		g.box(-0.12, -0.1, 0.56, 0.5, 0.12, 0.16, SAFETY if tier >= 2 else house.lightened(0.1))
	if S:
		# main housing with motor and outfeed (in front of the blade)
		g.box(0.32, -0.05, 0.05, 0.5, 0.72, 0.5, house)
		g.box(0.32, -0.05, 0.55, 0.42, 0.6, 0.06, house.darkened(0.15))
		if g.detail:
			# vent slots on the +u face
			for k3 in 4:
				g.line(Vector3(0.571, -0.3 + k3 * 0.08, 0.42), Vector3(0.571, -0.3 + k3 * 0.08, 0.28), Color(0, 0, 0, 0.35), 2.0)
	_motor(0.22, 0.42, 0.18, 0, Color("#3b6ea5"))
	_control_box(0.52, 0.38, 0.05, ctx)
	if active:
		_particles(Vector3(bc.x + 0.1, -0.02, bc.z - 0.1), Vector3(0.25, 0.3, 0.2), 6, ph, Color(0.93, 0.82, 0.6, 0.95), 2.6)


# ------------------------------------------------------------------ planer

func _planer(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var house := housing_color(Color(ctx["base"]), tier)
	var frame := frame_color(tier)
	var active := bool(ctx["active"])
	if S:
		# dust collector cyclone at the back
		g.cyl_z(-0.55, -0.5, 0.05, 0.12, 0.55, Color("#9aa4ad"))
		g.poly(PackedVector2Array([g.p(-0.67, -0.5, 0.6), g.p(-0.55, -0.62, 0.86), g.p(-0.43, -0.5, 0.6)]), Color("#b5bdc4"))
		g.cyl_z(-0.55, -0.5, 0.6, 0.05, 0.42, Color("#8c969e"))
		# long cast-iron body + infeed / outfeed tables
		g.box(0.0, 0.0, 0.05, 1.45, 0.6, 0.3, house)
		g.box(-0.42, 0.0, 0.35, 0.55, 0.52, 0.03, Color("#aeb6bd"))
		g.box(0.42, 0.0, 0.35, 0.55, 0.52, 0.03, Color("#aeb6bd"))
	if D and (active or float(ctx["in_fill"]) > 0.05):
		# board sliding through
		var bu := -0.6 + fmod(ph * 0.45, 1.0) * 1.2
		products.draw_item(String(ctx["in_res"]) if bu < 0.0 else String(ctx["out_res"]), ctx["res_defs"], Vector3(bu, 0.0, 0.38), 0, 1.15)
	# cutter head housing bridging the table (occluder over the board)
	g.box(0.0, 0.0, 0.38, 0.34, 0.66, 0.2, house.darkened(0.1))
	g.cyl_h(1, 0.0, 0.0, 0.58, 0.07, 0.6, frame, frame.darkened(0.3))
	g.box(0.0, -0.22, 0.6, 0.22, 0.2, 0.1, Color("#c0c7cd"))
	if g.detail:
		# dust duct up to the cyclone
		var duct := PackedVector2Array([g.p(0.0, -0.22, 0.7), g.p(-0.2, -0.36, 0.9), g.p(-0.55, -0.5, 1.02)])
		g.ci.draw_polyline(duct, Color("#3d4349"), 9.0, true)
		g.ci.draw_polyline(duct, Color("#6f7880"), 6.0, true)
		var hw := g.p(0.0, 0.34, 0.24)
		if S:
			g.ci.draw_arc(hw, 9.0, 0, TAU, 16, Color("#2c3e50"), 2.5, true)
		if D:
			var a := ph * 2.0
			g.ci.draw_line(hw, hw + Vector2(cos(a), sin(a) * 0.6) * 9.0, Color("#2c3e50"), 2.0)
	_control_box(0.55, 0.36, 0.05, ctx)
	if active:
		_particles(Vector3(0.15, 0.1, 0.45), Vector3(0.35, 0.25, 0.15), 5, ph, Color(0.96, 0.88, 0.68, 0.9), 2.2)


# ------------------------------------------------------------------ CNC router

func _cnc(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var frame := frame_color(tier)
	var house := housing_color(Color(ctx["base"]), tier)
	var active := bool(ctx["active"])
	if S:
		# control cabinet at the back corner
		g.box(-0.62, -0.55, 0.05, 0.26, 0.2, 0.62, Color("#dfe3e6") if tier < 5 else Color("#2b3036"))
		# machine bed + MDF spoil board
		g.box(0.0, 0.05, 0.05, 1.35, 1.05, 0.32, frame)
		g.box(0.0, 0.05, 0.37, 1.25, 0.95, 0.03, Color("#cdb48b"))
		if g.detail:
			for k in 5:
				var u := -0.5 + k * 0.25
				g.line(Vector3(u, -0.42, 0.401), Vector3(u, 0.52, 0.401), Color(0, 0, 0, 0.12), 1.0)
		# workpiece clamped on the bed
		products.draw_item(String(ctx["in_res"]), ctx["res_defs"], Vector3(0.0, 0.05, 0.4), 0, 1.6)
		# rails
		g.box(0.0, -0.46, 0.4, 1.3, 0.06, 0.06, STEEL_DARK)
		g.box(0.0, 0.56, 0.4, 1.3, 0.06, 0.06, STEEL_DARK)
	if D:
		var scr := Color(0.15, 0.75, 1.0, 0.65 + 0.25 * sin(float(ctx["t"]) * 2.0)) if active else Color(0.1, 0.2, 0.3, 0.8)
		g.panel_v(-0.62, -0.449, 0.42, 0.18, 0.14, scr)
		# gantry moving along u, carriage along v
		var gu := sin(ph * TAU * 0.5) * 0.42
		var cv := 0.05 + sin(ph * TAU * 1.3) * 0.32
		g.box(gu, -0.46, 0.46, 0.14, 0.1, 0.38, house)
		g.box(gu, 0.05, 0.84, 0.16, 1.12, 0.12, house)
		g.box(gu + 0.1, cv, 0.56, 0.12, 0.14, 0.34, Color("#eceff1"))
		g.cyl_z(gu + 0.1, cv, 0.43, 0.035, 0.13, Color("#5d6d7e"))
		g.box(gu, 0.56, 0.46, 0.14, 0.1, 0.38, house)
		if g.detail:
			# cable chain
			g.ci.draw_polyline(PackedVector2Array([g.p(gu, 0.6, 0.9), g.p(gu - 0.2, 0.62, 1.0), g.p(-0.55, -0.45, 0.68)]), Color("#222"), 3.0, true)
		if active:
			_particles(Vector3(gu + 0.1, cv, 0.42), Vector3(0.2, 0.2, 0.15), 6, ph * 1.7, Color(0.95, 0.85, 0.6, 0.95), 1.8, 0.3)
	if tier >= 4:
		# polycarbonate enclosure (occluder)
		g.quad(Vector3(0.68, -0.48, 0.38), Vector3(0.68, 0.58, 0.38), Vector3(0.68, 0.58, 1.0), Vector3(0.68, -0.48, 1.0), GLASS)
		g.quad(Vector3(-0.68, 0.58, 0.38), Vector3(0.68, 0.58, 0.38), Vector3(0.68, 0.58, 1.0), Vector3(-0.68, 0.58, 1.0), GLASS)


# ------------------------------------------------------------------ assembly cell

func _assembly(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var frame := frame_color(tier)
	var active := bool(ctx["active"])
	if S:
		# safety fence (back sides)
		if tier >= 1 and g.detail:
			var fc := Color(SAFETY.r, SAFETY.g, SAFETY.b, 0.9) if tier >= 2 else Color("#7f8c8d")
			for k in 6:
				g.box(-0.78 + k * 0.31, -0.7, 0.05, 0.03, 0.03, 0.55, fc, false)
				g.box(-0.78, -0.7 + k * 0.27, 0.05, 0.03, 0.03, 0.55, fc, false)
			g.quad(Vector3(-0.78, -0.7, 0.12), Vector3(0.78, -0.7, 0.12), Vector3(0.78, -0.7, 0.58), Vector3(-0.78, -0.7, 0.58), Color(0.3, 0.33, 0.36, 0.25))
			g.quad(Vector3(-0.78, -0.7, 0.12), Vector3(-0.78, 0.7, 0.12), Vector3(-0.78, 0.7, 0.58), Vector3(-0.78, -0.7, 0.58), Color(0.3, 0.33, 0.36, 0.25))
		# parts rack / input bin at the back
		g.box(-0.5, -0.4, 0.05, 0.4, 0.35, 0.22, Color("#5b6b7a"))
		for k2 in 3:
			products.draw_item(String(ctx["in_res"]), ctx["res_defs"], Vector3(-0.58 + k2 * 0.08, -0.4, 0.28 + k2 * 0.02), 1, 0.8)
		# work table
		g.box(0.25, 0.1, 0.05, 0.8, 0.75, 0.04, frame)
		for lu in [-0.12, 0.62]:
			for lv in [-0.24, 0.44]:
				g.box(lu, lv, 0.05, 0.04, 0.04, 0.3, frame.darkened(0.2))
		g.box(0.25, 0.1, 0.35, 0.8, 0.75, 0.04, Color("#9da7b0"))
		# piece being assembled on the table
		if active:
			products.draw_item(String(ctx["out_res"]), ctx["res_defs"], Vector3(0.3, 0.12, 0.39), 0, 1.4)
		# robot pedestal beside the table (top level with the table)
		g.box(-0.48, 0.32, 0.05, 0.26, 0.26, 0.3, Color("#3d4247"))
		g.cyl_z(-0.48, 0.32, 0.35, 0.12, 0.06, Color("#2b2f33"))
	_control_box(0.6, -0.58, 0.05, ctx)
	if D:
		# industrial robot (moving)
		var base := Vector3(-0.48, 0.32, 0.35)
		var yaw := -0.25 + sin(ph * TAU * 0.5) * 0.75
		var sh := 1.0 + sin(ph * TAU) * 0.2
		var el := -1.75 + sin(ph * TAU + 1.0) * 0.3
		var j0 := base + Vector3(0, 0, 0.06)
		g.cyl_z(j0.x, j0.y, j0.z, 0.1, 0.1, ROBOT)
		var j1 := j0 + Vector3(0, 0, 0.14)
		var j2 := j1 + Vector3(cos(sh) * cos(yaw), cos(sh) * sin(yaw), sin(sh)) * 0.42
		var j3 := j2 + Vector3(cos(sh + el) * cos(yaw), cos(sh + el) * sin(yaw), sin(sh + el)) * 0.38
		_arm(j1, j2, 13.0, ROBOT)
		g.ci.draw_circle(g.p(j2.x, j2.y, j2.z), 7.5, Color("#3d4247"))
		_arm(j2, j3, 10.0, ROBOT.lightened(0.08))
		var tool := j3 + Vector3(0, 0, -0.08)
		g.line(j3, tool, Color("#3d4247"), 5.0)
		g.line(tool + Vector3(-0.03, 0, 0), tool + Vector3(-0.03, 0, -0.05), Color("#222"), 2.5)
		g.line(tool + Vector3(0.03, 0, 0), tool + Vector3(0.03, 0, -0.05), Color("#222"), 2.5)
		if active and g.detail and fmod(ph, 1.0) < 0.12:
			g.ci.draw_circle(g.p(tool.x, tool.y, tool.z - 0.06), 5.0, Color(1, 0.9, 0.5, 0.8))


func _arm(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var pa := g.p(a.x, a.y, a.z)
	var pb := g.p(b.x, b.y, b.z)
	g.ci.draw_line(pa, pb, Color(0.12, 0.12, 0.12, 0.8), w + 3.0, true)
	g.ci.draw_line(pa, pb, col, w, true)
	g.ci.draw_line(pa + Vector2(-w * 0.2, -w * 0.25), pb + Vector2(-w * 0.2, -w * 0.25), col.lightened(0.3), w * 0.3, true)


# ------------------------------------------------------------------ paint booth

func _paint_booth(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var house := housing_color(Color(ctx["base"]), tier)
	var active := bool(ctx["active"])
	var paint := Color(String(ctx["res_defs"].get(String(ctx["out_res"]), {}).get("color", "#3f7cac")))
	if S:
		# back walls (inside visible through the open front)
		g.box(0.0, -0.66, 0.05, 1.5, 0.08, 0.85, house.lightened(0.25))
		g.box(-0.74, 0.0, 0.05, 0.08, 1.3, 0.85, house.lightened(0.15))
		if g.detail:
			for k in 5:
				g.panel_v(-0.5 + k * 0.25, -0.619, 0.25, 0.2, 0.45, Color(0.85, 0.88, 0.9, 0.8))
		# floor grating, overhead conveyor rail, spray robot column
		g.box(0.0, 0.0, 0.05, 1.4, 1.2, 0.02, Color("#5e6870"))
		g.box(0.0, 0.0, 0.86, 1.5, 0.05, 0.04, STEEL_DARK)
		g.box(0.32, 0.45, 0.05, 0.08, 0.08, 0.7, STEEL)
		# roof frame + exhaust stack
		g.box(0.0, -0.66, 0.9, 1.5, 0.1, 0.05, house.darkened(0.2))
		g.box(-0.74, 0.0, 0.9, 0.1, 1.3, 0.05, house.darkened(0.2))
		g.cyl_z(-0.55, -0.48, 0.95, 0.1, 0.25, Color("#9aa4ad"))
	if D:
		# hanging piece on the overhead conveyor
		var hu := -0.5 + fmod(ph * 0.35, 1.0) * 1.0
		g.line(Vector3(hu, 0.0, 0.86), Vector3(hu, 0.0, 0.62), Color("#333"), 1.5)
		var item := String(ctx["out_res"]) if hu > -0.1 else String(ctx["in_res"])
		products.draw_item(item, ctx["res_defs"], Vector3(hu, 0.0, 0.38), 0, 1.25)
		# spray gun on an oscillating arm
		var gz := 0.4 + sin(ph * TAU * 1.5) * 0.18
		g.box(0.25, 0.38, gz, 0.12, 0.08, 0.06, Color("#2c3e50"))
		if active:
			for k2 in (3 if not g.detail else 9):
				var t := fmod(ph * 2.5 + k2 / 9.0, 1.0)
				var pos := Vector3(0.22 - t * 0.25, 0.34 - t * 0.3, gz + 0.02 + sin(k2 * 7.0) * 0.06 * t)
				g.ci.draw_circle(g.p(pos.x, pos.y, pos.z), 3.0 + 7.0 * t, Color(paint.r, paint.g, paint.b, 0.4 * (1.0 - t)))
		if g.detail:
			var fc := g.p(-0.55, -0.48, 1.2)
			for k3 in 3:
				var a := ph * 8.0 + k3 * TAU / 3.0
				g.ci.draw_line(fc, fc + Vector2(cos(a), sin(a) * 0.5) * 10.0, Color("#3d4349"), 3.0)
		# drying lamps (warm glow)
		if tier >= 2 and active:
			g.ci.draw_circle(g.p(0.4, -0.6, 0.75), 8.0, Color(1.0, 0.6, 0.2, 0.55 + 0.2 * sin(float(ctx["t"]) * 5.0)))
	if tier >= 3:
		# glass front panel (occluder)
		g.quad(Vector3(0.75, -0.62, 0.07), Vector3(0.75, 0.62, 0.07), Vector3(0.75, 0.62, 0.9), Vector3(0.75, -0.62, 0.9), GLASS)


# ------------------------------------------------------------------ packer

func _packer(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var tier := int(ctx["tier"])
	var frame := frame_color(tier)
	var house := housing_color(Color(ctx["base"]), tier)
	var active := bool(ctx["active"])
	if S:
		# flat cardboard magazine at the back
		g.box(-0.45, -0.48, 0.05, 0.5, 0.35, 0.3, Color("#ad8a55"))
		if g.detail:
			for k in 5:
				g.line(Vector3(-0.2, -0.65, 0.1 + k * 0.05), Vector3(-0.2, -0.31, 0.1 + k * 0.05), Color(0, 0, 0, 0.2), 1.0)
		# pallet with finished cartons (follows real output stock)
		var stack := int(round(float(ctx["out_fill"]) * 6.0))
		g.box(0.48, 0.45, 0.05, 0.5, 0.42, 0.06, WOOD.darkened(0.15))
		for k2 in stack:
			var su := 0.38 + (k2 % 2) * 0.2
			var sz := 0.11 + int(k2 / 2) * 0.16
			products.draw_item(String(ctx["out_res"]), ctx["res_defs"], Vector3(su, 0.45, sz), 0, 0.9)
		# in-line conveyor + rear portal post
		g.box(0.0, -0.02, 0.05, 1.5, 0.4, 0.24, frame)
		g.box(0.0, -0.02, 0.29, 1.5, 0.34, 0.02, RUBBER)
		g.box(-0.05, -0.27, 0.31, 0.08, 0.06, 0.62, house)
	if D:
		var bu := -0.6 + fmod(ph * 0.5, 1.0) * 1.2
		products.draw_item(String(ctx["out_res"]) if bu > 0.05 else String(ctx["in_res"]), ctx["res_defs"], Vector3(bu, -0.02, 0.31), 0, 1.1)
	# front post and portal beam (occluders), press plate, tape head
	g.box(-0.05, 0.23, 0.31, 0.08, 0.06, 0.62, house)
	g.box(-0.05, -0.02, 0.9, 0.16, 0.6, 0.1, house.darkened(0.1))
	if D:
		var pz := 0.55 + absf(sin(ph * TAU)) * 0.25
		g.line(Vector3(-0.05, -0.02, 0.9), Vector3(-0.05, -0.02, pz + 0.06), Color("#bdc3c7"), 5.0)
		g.box(-0.05, -0.02, pz, 0.26, 0.3, 0.05, Color("#34495e"))
	g.cyl_h(1, 0.22, -0.02, 0.5, 0.06, 0.12, Color("#d35400"), Color("#f5cba7"))
	if tier >= 3 and g.detail:
		# label printer
		if S:
			g.box(0.3, -0.34, 0.31, 0.16, 0.12, 0.2, Color("#ecf0f1"))
		if D and active:
			g.ci.draw_circle(g.p(0.3, -0.27, 0.46), 3.0, Color(0.2, 1.0, 0.4, 0.9))


# ------------------------------------------------------------------ dock / warehouse

func _dock(ctx: Dictionary) -> void:
	var ph := float(ctx["ph"])
	var t := float(ctx["t"])
	var tier := int(ctx["tier"])
	var fill := float(ctx["in_fill"])
	var wall := Color("#9aa5ae")
	if S:
		# warehouse building at the back
		g.box(-0.25, -0.35, 0.05, 1.1, 0.7, 0.75, wall)
		if g.detail:
			# corrugation on the visible faces
			for k in 9:
				var v := -0.68 + k * 0.08
				g.line(Vector3(0.301, v, 0.06), Vector3(0.301, v, 0.79), Color(0, 0, 0, 0.12), 1.0)
			for k2 in 12:
				var u := -0.78 + k2 * 0.09
				g.line(Vector3(u, 0.001, 0.06), Vector3(u, 0.001, 0.79), Color(0, 0, 0, 0.1), 1.0)
		# roof edge + roll-up doors on the +v face
		g.box(-0.25, -0.35, 0.8, 1.16, 0.76, 0.04, wall.darkened(0.3))
		for d in 2:
			var du := -0.55 + d * 0.5
			g.panel_v(du, 0.002, 0.06, 0.34, 0.48, Color("#5d6d7e"))
			if g.detail:
				for s in 6:
					g.line(Vector3(du - 0.17, 0.003, 0.1 + s * 0.07), Vector3(du + 0.17, 0.003, 0.1 + s * 0.07), Color(0, 0, 0, 0.25), 1.0)
			g.box(du, 0.06, 0.58, 0.4, 0.12, 0.03, Color("#e67e22"))   # awning
		# loading platform with stacked pallets (real finished stock)
		g.box(0.0, 0.25, 0.05, 1.5, 0.5, 0.14, CONCRETE.darkened(0.1))
		var pallets := int(round(fill * 4.0))
		for k3 in pallets:
			var pu := -0.55 + k3 * 0.3
			g.box(pu, 0.28, 0.19, 0.24, 0.22, 0.04, WOOD.darkened(0.2))
			for layer in 2:
				products.draw_item(String(ctx["in_res"]), ctx["res_defs"], Vector3(pu, 0.28, 0.23 + layer * 0.15), 0, 0.85)
	if D:
		# forklift shuttling between the line end and the trucks
		var fk := fmod(ph * 0.35, 1.0)
		var fu := lerpf(-0.4, 0.55, 0.5 - 0.5 * cos(fk * TAU))
		_forklift(Vector3(fu, 0.58, 0.05), fk < 0.5, String(ctx["in_res"]), ctx["res_defs"])
		if tier >= 3:
			var blink := 0.5 + 0.5 * sin(t * 4.0)
			g.ci.draw_circle(g.p(0.3, 0.0, 0.7), 4.0, Color(0.2, 1.0, 0.4, 0.4 + 0.6 * blink))


func _forklift(pos: Vector3, loaded: bool, res: String, defs: Dictionary) -> void:
	var c := Color("#f39c12")
	g.box(pos.x, pos.y, pos.z + 0.03, 0.22, 0.16, 0.12, c)
	g.box(pos.x - 0.06, pos.y, pos.z + 0.15, 0.1, 0.14, 0.02, Color("#2c3e50"))
	g.line(Vector3(pos.x - 0.1, pos.y - 0.07, pos.z + 0.15), Vector3(pos.x - 0.1, pos.y - 0.07, pos.z + 0.32), Color("#2c3e50"), 2.0)
	g.line(Vector3(pos.x - 0.1, pos.y + 0.07, pos.z + 0.15), Vector3(pos.x - 0.1, pos.y + 0.07, pos.z + 0.32), Color("#2c3e50"), 2.0)
	g.box(pos.x - 0.06, pos.y, pos.z + 0.32, 0.12, 0.16, 0.02, Color("#2c3e50"))
	# mast and forks at the front (+u)
	g.box(pos.x + 0.13, pos.y, pos.z + 0.03, 0.03, 0.14, 0.34, Color("#4a535c"))
	g.box(pos.x + 0.2, pos.y, pos.z + 0.05, 0.14, 0.12, 0.015, Color("#4a535c"))
	if loaded:
		products.draw_item(res, defs, Vector3(pos.x + 0.21, pos.y, pos.z + 0.07), 0, 0.75, true)
	for wu in [-0.07, 0.07]:
		g.ci.draw_circle(g.p(pos.x + wu, pos.y + 0.085, pos.z + 0.03), 3.5, Color("#1b1b1b"))


# ------------------------------------------------------------------ generic

func _generic(ctx: Dictionary) -> void:
	var house := housing_color(Color(ctx["base"]), int(ctx["tier"]))
	g.box(0.0, 0.0, 0.05, 1.2, 0.9, 0.5, house)
	g.box(0.0, 0.0, 0.55, 0.9, 0.6, 0.12, house.darkened(0.15))
	_control_box(0.45, 0.5, 0.05, ctx)


# ------------------------------------------------------------------ tier extras

func _tier_extras(visual: String, ctx: Dictionary) -> void:
	var tier := int(ctx["tier"])
	if visual == "supply" or visual == "dock":
		return
	var t := float(ctx["t"])
	# stack light (andon tower): automatic tier and above
	if tier >= 3:
		var sp := Vector3(-0.74, 0.64, 0.05)
		var st := String(ctx.get("status", "ok"))
		var cols := [Color("#e74c3c"), Color("#f1c40f"), Color("#2ecc71")]
		var lit := 2 if st == "ok" else (1 if st in ["starved", "low_power", "manual"] else 0)
		if S:
			g.cyl_z(sp.x, sp.y, sp.z, 0.025, 0.7, Color("#5d6d7e"))
			for k in 3:
				var c: Color = cols[k]
				if k != lit:
					c = c.darkened(0.65)
				g.cyl_z(sp.x, sp.y, 0.75 + k * 0.07, 0.04, 0.065, c)
		if D and g.detail:
			var c2: Color = cols[lit]
			g.ci.draw_circle(g.p(sp.x, sp.y, 0.79 + lit * 0.07), 9.0, Color(c2.r, c2.g, c2.b, 0.25 + 0.1 * sin(t * 4.0)))
	# advanced tier: LED strip along the pad edge
	if tier >= 5 and g.detail and D:
		var a := 0.5 + 0.5 * sin(t * 2.0)
		g.line(Vector3(-0.86, 0.76, 0.06), Vector3(0.86, 0.76, 0.06), Color(0.3, 0.9, 1.0, 0.5 + 0.4 * a), 3.0)
		g.line(Vector3(0.86, -0.76, 0.06), Vector3(0.86, 0.76, 0.06), Color(0.3, 0.9, 1.0, 0.5 + 0.4 * a), 3.0)


# ------------------------------------------------------------------ trucks

## Flatbed truck driving along local u (cab at the +u end). Cargo follows the
## resource it carries. alpha < 0.5 hides it (it has left the yard).
func truck(pos: Vector3, axis: int, cab: Color, cargo: String, defs: Dictionary, loaded: bool, alpha: float = 1.0) -> void:
	if alpha < 0.5:
		return
	var u := pos.x
	var v := pos.y
	g.shadow(u, v, 0.8, 0.3, 0.2)
	# chassis + flatbed
	g.box(u - 0.08, v, 0.06, 0.62, 0.26, 0.06, Color("#2f3438"))
	g.box(u - 0.12, v, 0.12, 0.56, 0.28, 0.03, Color("#7f8c8d"))
	if loaded and cargo != "":
		if ProductArt.shape_of(cargo, defs) == "log":
			for k in 3:
				g.cyl_h(0, u - 0.12, v - 0.08 + k * 0.08, 0.15, 0.04, 0.5, BARK, END_GRAIN)
			g.cyl_h(0, u - 0.12, v - 0.04, 0.22, 0.04, 0.5, BARK, END_GRAIN)
			g.cyl_h(0, u - 0.12, v + 0.04, 0.22, 0.04, 0.5, BARK, END_GRAIN)
		else:
			for k2 in 2:
				products.draw_item(cargo, defs, Vector3(u - 0.28 + k2 * 0.24, v, 0.15), 0, 0.9, true)
	# cab
	g.box(u + 0.31, v, 0.06, 0.18, 0.27, 0.26, cab)
	g.panel_u(u + 0.401, v, 0.2, 0.22, 0.1, Color(0.6, 0.8, 0.95, 0.9))
	g.panel_v(u + 0.33, v + 0.136, 0.2, 0.08, 0.08, Color(0.6, 0.8, 0.95, 0.9))
	# wheels on the visible side
	for wu in [-0.3, -0.12, 0.3]:
		var c := g.p(u + wu, v + 0.14, 0.06)
		g.ci.draw_circle(c, 6.0, Color("#151515"))
		g.ci.draw_circle(c, 2.5, Color("#8a8a8a"))
