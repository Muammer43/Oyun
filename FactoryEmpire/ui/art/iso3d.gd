class_name Iso3D
extends RefCounted
## Tiny isometric 3D painter for procedural art.
##
## Coordinates are in *tiles* (x, y on the floor, z up). A local frame can be
## rotated by swapping the floor axes so a machine can face the direction its
## products flow. Faces are shaded from a fixed light (upper left): top faces
## brightest, +y faces (screen-left) medium, +x faces (screen-right) darkest.
## Visible faces only (camera looks along -x -y -z), so callers draw parts
## back-to-front (small x + y first).

const EX := Vector2(64.0, 32.0)    # screen offset of +1 tile along world x
const EY := Vector2(-64.0, 32.0)   # +1 tile along world y
const EZ := Vector2(0.0, -64.0)    # +1 tile up

const SHADE_TOP := 1.0
const SHADE_Y := 0.84
const SHADE_X := 0.66

var ci: CanvasItem
var origin := Vector2.ZERO
var swap := false            # local u -> world y, local v -> world x
var outline := true
var outline_col := Color(0.08, 0.09, 0.11, 0.55)
var detail := true           # false in low-performance mode
var scale := 1.0             # uniform model scale (machines are drawn larger than 1:1)


func _init(canvas: CanvasItem) -> void:
	ci = canvas


func at(o: Vector2, swapped: bool = false) -> Iso3D:
	origin = o
	swap = swapped
	return self


## Local (u, v, z) -> screen.
func p(u: float, v: float, z: float = 0.0) -> Vector2:
	if swap:
		return origin + (EX * v + EY * u + EZ * z) * scale
	return origin + (EX * u + EY * v + EZ * z) * scale


static func shade(col: Color, k: float) -> Color:
	if k >= 1.0:
		return col.lightened(minf(0.5, (k - 1.0) + 0.12))
	return Color(col.r * k, col.g * k, col.b * k, col.a)


## Shade factor of the local +u face and the local +v face.
func _su() -> float:
	return SHADE_Y if swap else SHADE_X


func _sv() -> float:
	return SHADE_X if swap else SHADE_Y


func poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() >= 3:
		ci.draw_colored_polygon(pts, col)


func grad(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	ci.draw_polygon(pts, cols)


func edge(pts: PackedVector2Array, closed: bool = true, w: float = 1.4, col: Color = Color(0, 0, 0, 0)) -> void:
	if not outline:
		return
	var c := outline_col if col.a == 0.0 else col
	var q := pts.duplicate()
	if closed:
		q.append(pts[0])
	ci.draw_polyline(q, c, w, true)


## Axis-aligned box. (u, v) = centre of the footprint, z = bottom.
## Projects its 7 visible corners once (hot path: hundreds of boxes/frame).
func box(u: float, v: float, z: float, su: float, sv: float, sz: float, col: Color, edges: bool = true) -> void:
	var hu := su * 0.5
	var hv := sv * 0.5
	var t00 := p(u - hu, v - hv, z + sz)
	var t10 := p(u + hu, v - hv, z + sz)
	var t11 := p(u + hu, v + hv, z + sz)
	var t01 := p(u - hu, v + hv, z + sz)
	var ct := shade(col, SHADE_TOP)
	if sz > 0.0001:
		var dz := (EZ * -sz) * scale
		var b10 := t10 + dz
		var b11 := t11 + dz
		var b01 := t01 + dz
		var cu := shade(col, _su())
		var cv := shade(col, _sv())
		if detail:
			var du := cu.darkened(0.12)
			var dv := cv.darkened(0.12)
			ci.draw_polygon(PackedVector2Array([t10, t11, b11, b10]), PackedColorArray([cu, cu, du, du]))
			ci.draw_polygon(PackedVector2Array([t01, t11, b11, b01]), PackedColorArray([cv, cv, dv, dv]))
		else:
			ci.draw_colored_polygon(PackedVector2Array([t10, t11, b11, b10]), cu)
			ci.draw_colored_polygon(PackedVector2Array([t01, t11, b11, b01]), cv)
		if detail:
			ci.draw_polygon(PackedVector2Array([t00, t10, t11, t01]), PackedColorArray([ct.lightened(0.08), ct, ct.darkened(0.04), ct]))
		else:
			ci.draw_colored_polygon(PackedVector2Array([t00, t10, t11, t01]), ct)
		if edges and outline:
			ci.draw_polyline(PackedVector2Array([t00, t10, b10, b11, b01, t01, t00]), outline_col, 1.4, true)
			if detail:
				ci.draw_polyline(PackedVector2Array([t10, t11, t01]), Color(1, 1, 1, 0.18), 1.0)
	else:
		ci.draw_colored_polygon(PackedVector2Array([t00, t10, t11, t01]), ct)
		if edges and outline:
			ci.draw_polyline(PackedVector2Array([t00, t10, t11, t01, t00]), outline_col, 1.2, true)


## Flat quad on a plane given by four local points (u, v, z).
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	poly(PackedVector2Array([p(a.x, a.y, a.z), p(b.x, b.y, b.z), p(c.x, c.y, c.z), p(d.x, d.y, d.z)]), col)


func line(a: Vector3, b: Vector3, col: Color, w: float = 2.0) -> void:
	ci.draw_line(p(a.x, a.y, a.z), p(b.x, b.y, b.z), col, w, true)


# ---- curved primitives: ellipses are built from two projected basis vectors
# and cached cos/sin tables (no per-point projection, no convex hull).

static var _trig := {}


## kind 0: full circle [0, TAU), 1: half circle [0, PI], 2: cylinder front arc.
static func _table(n: int, kind: int) -> PackedFloat32Array:
	var key := n * 4 + kind
	if _trig.has(key):
		return _trig[key]
	var a0: float = [0.0, 0.0, PI * 0.75][kind]
	var span: float = [TAU, PI, -PI][kind]
	var t := PackedFloat32Array()
	for k in n + 1:
		var a := a0 + span * k / n
		t.append(cos(a))
		t.append(sin(a))
	_trig[key] = t
	return t


func _eu() -> Vector2:
	return (EY if swap else EX) * scale


func _ev() -> Vector2:
	return (EX if swap else EY) * scale


## Ellipse lying on the floor plane (a disc seen in iso).
func disc(u: float, v: float, z: float, r: float, col: Color, seg: int = 20) -> void:
	var c := p(u, v, z)
	var A := _eu() * r
	var B := _ev() * r
	var t := _table(seg, 0)
	var pts := PackedVector2Array()
	pts.resize(seg)
	for k in seg:
		pts[k] = c + A * t[k * 2] + B * t[k * 2 + 1]
	poly(pts, col)


## Vertical cylinder (tanks, columns, motors). Gradient side, lit top.
func cyl_z(u: float, v: float, z: float, r: float, h: float, col: Color, seg: int = 18) -> void:
	var px := r * 64.0 * scale
	seg = 8 if px < 5.0 else (10 if px < 10.0 or not detail else seg)
	var cb := p(u, v, z)
	var ctop := cb + EZ * h * scale
	var A := _eu() * r
	var B := _ev() * r
	# visible side: from screen-left (135 deg) to screen-right (-45 deg) through the front
	var n := seg / 2
	var t := _table(n, 2)
	var side := PackedVector2Array()
	var cols := PackedColorArray()
	side.resize((n + 1) * 2)
	cols.resize((n + 1) * 2)
	var lo := SHADE_Y + 0.08
	var hi := SHADE_X - 0.06
	for k in n + 1:
		var cs := t[k * 2]
		var sn := t[k * 2 + 1]
		var off := A * cs + B * sn
		var nx := sn if swap else cs
		var c1 := shade(col, lerpf(lo, hi, nx * 0.5 + 0.5))
		side[k] = ctop + off
		cols[k] = c1
		side[(n + 1) * 2 - 1 - k] = cb + off
		cols[(n + 1) * 2 - 1 - k] = c1.darkened(0.1)
	grad(side, cols)
	var tt := _table(seg, 0)
	var top := PackedVector2Array()
	top.resize(seg + 1)
	for k2 in seg + 1:
		top[k2] = ctop + A * tt[(k2 % seg) * 2] + B * tt[(k2 % seg) * 2 + 1]
	poly(top.slice(0, seg), shade(col, SHADE_TOP))
	if outline and detail:
		ci.draw_polyline(top, Color(0, 0, 0, 0.25), 1.0, true)


## Horizontal cylinder along local u (axis = 0) or local v (axis = 1):
## rollers, logs, cutter heads, pipes. `cap` colours the visible end.
## Silhouette = the end ellipse swept along the axis (two half-ellipses
## joined at the points where the ellipse tangent is parallel to the axis).
func cyl_h(axis: int, u: float, v: float, z: float, r: float, length: float, col: Color, cap: Color = Color(0, 0, 0, 0), seg: int = 14) -> void:
	var px := r * 64.0 * scale
	seg = 6 if px < 4.0 else (8 if px < 8.0 or not detail else seg)
	var c := p(u, v, z + r)
	var d: Vector2
	var A: Vector2
	if axis == 0:
		d = _eu() * length
		A = _ev() * r
	else:
		d = _ev() * length
		A = _eu() * r
	var B := EZ * scale * r
	var c0 := c - d * 0.5
	var c1 := c + d * 0.5
	var th := atan2(B.cross(d), A.cross(d))
	var mid := A * cos(th + PI * 0.5) + B * sin(th + PI * 0.5)
	if mid.dot(d) > 0.0:
		th += PI
	var half := maxi(3, seg / 2)
	var t := _table(half, 1)
	# rotate the basis so the half-circle table starts at angle th
	var ct := cos(th)
	var st := sin(th)
	var A2 := A * ct + B * st
	var B2 := B * ct - A * st
	var hull := PackedVector2Array()
	hull.resize((half + 1) * 2)
	for k in half + 1:
		var off := A2 * t[k * 2] + B2 * t[k * 2 + 1]
		hull[k] = c0 + off
		hull[half + 1 + k] = c1 - off
	if detail:
		var cols := PackedColorArray()
		cols.resize(hull.size())
		var top_y := INF
		var bot_y := -INF
		for q in hull:
			top_y = minf(top_y, q.y)
			bot_y = maxf(bot_y, q.y)
		var inv := 1.0 / maxf(1.0, bot_y - top_y)
		for k2 in hull.size():
			cols[k2] = shade(col, lerpf(1.08, 0.62, (hull[k2].y - top_y) * inv))
		grad(hull, cols)
	else:
		poly(hull, shade(col, 0.85))
	# visible end cap (the +u or +v end faces the camera)
	var tc := _table(seg, 0)
	var ring := PackedVector2Array()
	ring.resize(seg)
	for k3 in seg:
		ring[k3] = c1 + A * tc[k3 * 2] + B * tc[k3 * 2 + 1]
	poly(ring, cap if cap.a > 0.0 else shade(col, 0.9))
	if outline and detail:
		ring.append(ring[0])
		ci.draw_polyline(ring, Color(0, 0, 0, 0.3), 1.0, true)


## Soft contact shadow under an object footprint.
func shadow(u: float, v: float, su: float, sv: float, alpha: float = 0.22) -> void:
	var e := 0.12
	poly(PackedVector2Array([p(u - su * 0.5 - e, v - sv * 0.5 + e * 2.0), p(u + su * 0.5 + e * 2.0, v - sv * 0.5 + e * 2.0),
		p(u + su * 0.5 + e * 2.0, v + sv * 0.5 + e * 2.0), p(u - su * 0.5 - e, v + sv * 0.5 + e * 2.0)]), Color(0, 0, 0, alpha))


## Hazard stripes on the top face of a thin box (safety rails, guards).
func hazard(u: float, v: float, z: float, su: float, sv: float, along_u: bool = true, n: int = 6) -> void:
	box(u, v, z, su, sv, 0.02, Color("#f1c40f"), false)
	if not detail:
		return
	for k in n:
		var t0 := -0.5 + (k + 0.25) / n
		var t1 := t0 + 0.5 / n
		if along_u:
			quad(Vector3(u + su * t0, v - sv * 0.5, z + 0.021), Vector3(u + su * t1, v - sv * 0.5, z + 0.021),
				Vector3(u + su * (t1 + 0.04), v + sv * 0.5, z + 0.021), Vector3(u + su * (t0 + 0.04), v + sv * 0.5, z + 0.021), Color("#1c1c1c"))
		else:
			quad(Vector3(u - su * 0.5, v + sv * t0, z + 0.021), Vector3(u - su * 0.5, v + sv * t1, z + 0.021),
				Vector3(u + su * 0.5, v + sv * (t1 + 0.04), z + 0.021), Vector3(u + su * 0.5, v + sv * (t0 + 0.04), z + 0.021), Color("#1c1c1c"))


## Glass panel on the +u or +v face of a box region (windows, screens).
func panel_u(u: float, v: float, z: float, sv: float, sz: float, col: Color) -> void:
	quad(Vector3(u, v - sv * 0.5, z + sz), Vector3(u, v + sv * 0.5, z + sz), Vector3(u, v + sv * 0.5, z), Vector3(u, v - sv * 0.5, z), col)


func panel_v(u: float, v: float, z: float, su: float, sz: float, col: Color) -> void:
	quad(Vector3(u - su * 0.5, v, z + sz), Vector3(u + su * 0.5, v, z + sz), Vector3(u + su * 0.5, v, z), Vector3(u - su * 0.5, v, z), col)
