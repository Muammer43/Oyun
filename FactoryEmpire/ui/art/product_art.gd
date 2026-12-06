class_name ProductArt
extends RefCounted
## Procedural product models (what travels on belts, sits on pallets, is
## worked on inside machines). The model is chosen by the resource's
## optional "shape" in the factory JSON, so new factories stay data-driven.
## Positions are local Iso3D coordinates of the item's bottom centre.

const DEFAULT_SHAPES := {
	"log": "log", "plank": "board", "planed_plank": "board_smooth",
	"furniture_part": "parts", "raw_furniture": "chair", "furniture": "chair",
	"packed_furniture": "carton", "ore": "ore", "ingot": "ingot", "metal_part": "gear",
}

var g: Iso3D


func _init(painter: Iso3D) -> void:
	g = painter


static func shape_of(res: String, defs: Dictionary) -> String:
	var d: Dictionary = defs.get(res, {})
	return String(d.get("shape", DEFAULT_SHAPES.get(res, "crate")))


## axis 0: long side along local u, 1: along local v.
## simple = true: cheaper model for the many items riding on belts.
func draw_item(res: String, defs: Dictionary, pos: Vector3, axis: int = 0, s: float = 1.0, simple: bool = false) -> void:
	var col := Color(String(defs.get(res, {}).get("color", "#cccccc")))
	var u := pos.x
	var v := pos.y
	var z := pos.z
	match shape_of(res, defs):
		"log":
			g.cyl_h(axis, u, v, z, 0.065 * s, 0.34 * s, Color("#5a3a1e"), Color("#e0b67c"))
		"board", "board_smooth":
			var smooth := shape_of(res, defs) == "board_smooth"
			var L := 0.36 * s
			var W := 0.11 * s
			_box_axis(axis, u, v, z, L, W, 0.03 * s, col)
			if g.detail and not simple:
				# grain / planed sheen
				for k in (2 if smooth else 3):
					var o := (-0.25 + k * 0.25) * W
					var c := Color(1, 1, 1, 0.35) if smooth else Color(0.35, 0.2, 0.08, 0.45)
					if axis == 0:
						g.line(Vector3(u - L * 0.45, v + o, z + 0.031 * s), Vector3(u + L * 0.45, v + o, z + 0.031 * s), c, 1.0)
					else:
						g.line(Vector3(u + o, v - L * 0.45, z + 0.031 * s), Vector3(u + o, v + L * 0.45, z + 0.031 * s), c, 1.0)
		"parts":
			_box_axis(axis, u, v, z, 0.22 * s, 0.15 * s, 0.025 * s, col)
			if axis == 0:
				g.cyl_h(0, u, v + 0.02 * s, z + 0.025 * s, 0.022 * s, 0.24 * s, col.darkened(0.12), col.lightened(0.2))
			else:
				g.cyl_h(1, u + 0.02 * s, v, z + 0.025 * s, 0.022 * s, 0.24 * s, col.darkened(0.12), col.lightened(0.2))
		"chair":
			_chair(u, v, z, s, col, axis, simple)
		"carton":
			var bw := 0.2 * s
			var bd := 0.17 * s
			var bh := 0.14 * s
			_box_axis(axis, u, v, z, bw, bd, bh, col)
			if g.detail:
				# packing tape across the top and (close up) a shipping label
				if axis == 0:
					g.quad(Vector3(u - bw * 0.5, v - 0.015 * s, z + bh + 0.001), Vector3(u + bw * 0.5, v - 0.015 * s, z + bh + 0.001),
						Vector3(u + bw * 0.5, v + 0.015 * s, z + bh + 0.001), Vector3(u - bw * 0.5, v + 0.015 * s, z + bh + 0.001), Color(0.85, 0.7, 0.45))
					if not simple:
						g.panel_v(u + bw * 0.15, v + bd * 0.5 + 0.001, z + bh * 0.35, bw * 0.35, bh * 0.35, Color("#f4f6f7"))
				else:
					g.quad(Vector3(u - 0.015 * s, v - bw * 0.5, z + bh + 0.001), Vector3(u + 0.015 * s, v - bw * 0.5, z + bh + 0.001),
						Vector3(u + 0.015 * s, v + bw * 0.5, z + bh + 0.001), Vector3(u - 0.015 * s, v + bw * 0.5, z + bh + 0.001), Color(0.85, 0.7, 0.45))
					if not simple:
						g.panel_u(u + bd * 0.5 + 0.001, v + bw * 0.15, z + bh * 0.35, bw * 0.35, bh * 0.35, Color("#f4f6f7"))
		"ore":
			g.box(u - 0.03 * s, v, z, 0.12 * s, 0.1 * s, 0.07 * s, col)
			g.box(u + 0.05 * s, v + 0.03 * s, z, 0.08 * s, 0.08 * s, 0.05 * s, col.lightened(0.1))
		"ingot":
			_box_axis(axis, u, v, z, 0.24 * s, 0.09 * s, 0.05 * s, col)
			_box_axis(axis, u, v, z + 0.05 * s, 0.2 * s, 0.07 * s, 0.015 * s, col.lightened(0.15))
		"gear":
			g.cyl_z(u, v, z, 0.08 * s, 0.03 * s, col)
			g.disc(u, v, z + 0.031 * s, 0.03 * s, col.darkened(0.4))
		_:
			g.box(u, v, z, 0.16 * s, 0.16 * s, 0.13 * s, col)


func _box_axis(axis: int, u: float, v: float, z: float, l: float, w: float, h: float, col: Color) -> void:
	if axis == 0:
		g.box(u, v, z, l, w, h, col)
	else:
		g.box(u, v, z, w, l, h, col)


func _chair(u: float, v: float, z: float, s: float, col: Color, axis: int, simple: bool = false) -> void:
	var leg := col.darkened(0.2)
	var seat_z := z + 0.1 * s
	var o := 0.06 * s
	if simple:
		g.box(u, v, z, 0.14 * s, 0.14 * s, 0.1 * s, leg.darkened(0.25), false)
	else:
		for du in [-o, o]:
			for dv in [-o, o]:
				g.box(u + du, v + dv, z, 0.022 * s, 0.022 * s, 0.1 * s, leg, false)
	g.box(u, v, seat_z, 0.16 * s, 0.16 * s, 0.025 * s, col)
	# backrest on the -u (or -v) side, drawn after the seat
	if axis == 0:
		g.box(u - 0.068 * s, v, seat_z + 0.025 * s, 0.024 * s, 0.16 * s, 0.14 * s, col.lightened(0.05))
	else:
		g.box(u, v - 0.068 * s, seat_z + 0.025 * s, 0.16 * s, 0.024 * s, 0.14 * s, col.lightened(0.05))
