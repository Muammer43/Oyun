extends Node
## Main game screen: live factory view + HUD + panels (portrait, one-hand).

const NAV_H := 150.0
const TOP_H := 190.0

var view: FactoryView
var root: Control
var _top_inset := 0.0

# HUD
var cash_label: Label
var income_label: Label
var tech_label: Label
var gem_label: Label
var level_label: Label
var warn_panel: PanelContainer
var warn_label: Label
var warn_station := -1
var quest_card: PanelContainer
var quest_label: Label
var quest_bar: ProgressBar
var quest_claim: Button
var nav_buttons := {}
var toast_box: VBoxContainer

# panels
var content: PanelContainer          # upgrades / quests tab content
var content_kind := ""
var sheet: PanelContainer            # machine bottom sheet
var sheet_station := -1
var modal_layer: Control
var _refreshers: Array = []          # callables updating open panel rows
var _sheet_refreshers: Array = []
var _last_structure := ""


func _ready() -> void:
	if OS.is_debug_build() and not OS.get_cmdline_user_args().is_empty():
		var cap = load("res://core/capture.gd").new()
		add_child(cap)
		cap.setup(self)
	view = FactoryView.new()
	add_child(view)
	view.station_tapped.connect(_on_station_tapped)
	Game.station_upgraded.connect(view.on_station_upgraded)
	Game.station_upgraded.connect(_on_station_upgraded_toast)
	view.low_perf = bool(Game.settings.get("low_perf", false))

	var layer := CanvasLayer.new()
	add_child(layer)
	root = Control.new()
	root.theme = UIKit.make_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_compute_safe_area()
	_build_top_bar()
	_build_warning_and_quest()
	_build_nav()
	_build_toasts()
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal_layer)

	Game.changed.connect(_refresh)
	Game.notify.connect(_toast)
	Game.offline_report.connect(_show_offline)
	Loc.language_changed.connect(_on_language_changed)
	_refresh()
	if not Game.pending_offline.is_empty():
		_show_offline(Game.pending_offline)


func _compute_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	if screen.y > 0 and safe.size.y > 0:
		var vp_h := root.get_viewport_rect().size.y
		_top_inset = float(safe.position.y) / float(screen.y) * vp_h


# ---------------------------------------------------------------- HUD

func _build_top_bar() -> void:
	var bar := UIKit.panel(Color(0.11, 0.14, 0.2, 0.94), 0, 18)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TOP_H + _top_inset
	bar.add_theme_stylebox_override("panel", _top_style())
	root.add_child(bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	bar.add_child(v)
	var row1 := HBoxContainer.new()
	v.add_child(row1)
	row1.add_child(UIKit.Icon.new("coin", Color.WHITE, 64))
	cash_label = UIKit.label("$0", 58, Color.WHITE)
	cash_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row1.add_child(cash_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(sp)
	income_label = UIKit.label("+$0/dk", 36, Color("#2ecc71"), HORIZONTAL_ALIGNMENT_RIGHT)
	income_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row1.add_child(income_label)
	var row2 := HBoxContainer.new()
	v.add_child(row2)
	# Tech points (research, V0.3) and premium tokens (optional, V0.5) are
	# hidden until a way to earn/spend them exists - no dead counters.
	var tech_icon := UIKit.Icon.new("flask", Color.WHITE, 38)
	row2.add_child(tech_icon)
	tech_label = _hud_label("0", 30, UIKit.MUTED)
	row2.add_child(tech_label)
	var gem_icon := UIKit.Icon.new("gem", Color.WHITE, 38)
	row2.add_child(gem_icon)
	gem_label = _hud_label("0", 30, UIKit.MUTED)
	row2.add_child(gem_label)
	for c in [tech_icon, tech_label, gem_icon, gem_label]:
		c.visible = false
	row2.add_child(UIKit.Icon.new("factory", Color("#bdc3c7"), 38))
	level_label = _hud_label("", 30, Color("#bdc3c7"))
	row2.add_child(level_label)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(sp2)
	var gear := Button.new()
	gear.custom_minimum_size = Vector2(84, 64)
	gear.focus_mode = Control.FOCUS_NONE
	UIKit.tint(gear, UIKit.PANEL_LIGHT)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(UIKit.Icon.new("gear", Color("#ecf0f1"), 44))
	gear.add_child(cc)
	gear.pressed.connect(_show_settings)
	row2.add_child(gear)


func _hud_label(text: String, size: int, col: Color) -> Label:
	var l := UIKit.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _top_style() -> StyleBoxFlat:
	var s := UIKit.style(Color(0.11, 0.14, 0.2, 0.94), 0, Color.TRANSPARENT, 0, 18)
	s.content_margin_top = 18 + _top_inset
	s.corner_radius_bottom_left = 32
	s.corner_radius_bottom_right = 32
	return s


func _build_warning_and_quest() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = TOP_H + _top_inset + 12
	box.offset_left = 20
	box.offset_right = -20
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	root.add_child(box)

	warn_panel = UIKit.panel(Color(0.75, 0.22, 0.17, 0.92), 20, 14)
	warn_label = UIKit.label("", 28, Color.WHITE)
	warn_panel.add_child(warn_label)
	warn_panel.gui_input.connect(func(e):
		if _is_click(e) and warn_station >= 0:
			_open_sheet(warn_station))
	box.add_child(warn_panel)

	quest_card = UIKit.panel(Color(0.14, 0.18, 0.26, 0.92), 20, 14)
	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 6)
	quest_card.add_child(qv)
	var qh := HBoxContainer.new()
	qv.add_child(qh)
	quest_label = UIKit.label("", 28)
	quest_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qh.add_child(quest_label)
	quest_claim = UIKit.button(Loc.t("q.claim"), func(): Game.claim_quest(), UIKit.GOOD, 28, 64)
	qh.add_child(quest_claim)
	quest_bar = UIKit.progress(0, 1, UIKit.BLUE, 14)
	qv.add_child(quest_bar)
	quest_card.gui_input.connect(func(e):
		if _is_click(e):
			_show_tab("quests"))
	box.add_child(quest_card)


func _is_click(e: InputEvent) -> bool:
	return (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventScreenTouch and e.pressed)


func _build_nav() -> void:
	var nav := UIKit.panel(Color(0.11, 0.14, 0.2, 0.96), 0, 12)
	nav.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	nav.offset_top = -NAV_H
	var s := UIKit.style(Color(0.11, 0.14, 0.2, 0.96), 0, Color.TRANSPARENT, 0, 12)
	s.corner_radius_top_left = 32
	s.corner_radius_top_right = 32
	nav.add_theme_stylebox_override("panel", s)
	root.add_child(nav)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	nav.add_child(h)
	for tab in [["factory", "factory", "nav.factory"], ["upgrades", "up", "nav.upgrades"], ["quests", "list", "nav.quests"]]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, NAV_H - 24)
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 2)
		var ic := UIKit.Icon.new(tab[1], Color.WHITE, 48)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(ic)
		var lb := UIKit.label(Loc.t(tab[2]), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lb)
		b.add_child(vb)
		var key: String = tab[0]
		b.pressed.connect(func(): _show_tab(key))
		h.add_child(b)
		nav_buttons[key] = {"button": b, "label": lb, "loc": tab[2]}
	_style_nav("factory")


func _style_nav(active: String) -> void:
	for k in nav_buttons.keys():
		var b: Button = nav_buttons[k]["button"]
		UIKit.tint(b, UIKit.ACCENT if k == active else UIKit.PANEL_LIGHT)


func _build_toasts() -> void:
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_box.offset_top = TOP_H + _top_inset + 260
	toast_box.offset_left = -440
	toast_box.offset_right = 440
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)


func _toast(text: String, kind: String = "info") -> void:
	var col := UIKit.PANEL_LIGHT
	match kind:
		"good": col = UIKit.GOOD
		"warn": col = Color("#d35400")
		"bad": col = UIKit.BAD
	var p := UIKit.panel(Color(col.r, col.g, col.b, 0.95), 20, 16)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIKit.label(text, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	p.add_child(l)
	toast_box.add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)
	while toast_box.get_child_count() > 3:
		toast_box.get_child(0).queue_free()
		break


func _on_station_upgraded_toast(i: int, tier_up: bool) -> void:
	if tier_up and i >= 0:
		var lv := int(Game.sim.stations[i]["level"])
		_toast(Loc.t("toast.tier_up", [Loc.t(String(Game.sim.sdef(i)["name_key"])), Loc.t(EconomyRules.tier_key(lv, Game.sim.econ))]), "good")


# ---------------------------------------------------------------- refresh

func _refresh() -> void:
	var sim := Game.sim
	cash_label.text = BigNum.money(sim.cash)
	var inc := sim.income_per_sec * 60.0
	income_label.text = ("+" if inc >= 0 else "") + BigNum.money(inc) + Loc.t("ui.per_min")
	level_label.text = Loc.t("ui.factory_level", [sim.factory_level()])
	tech_label.text = "0"
	gem_label.text = "0"
	_refresh_warning()
	_refresh_quest()
	# tutorial pointer
	var q := Game.quests.current()
	view.highlight_station = Game.quests.target_station(sim) if (q.get("tutorial", false) and not Game.quests.can_claim(sim) and sheet == null) else -1
	# structure change (unlock) -> rebuild open panels
	var structure := "%d-%d" % [sim.end_station_index(), sim.next_locked_index()]
	if structure != _last_structure:
		_last_structure = structure
		view.frame_factory(true)
		if content != null:
			_show_tab(content_kind, true)
	for r in _refreshers:
		r.call()
	for r2 in _sheet_refreshers:
		r2.call()


func _refresh_warning() -> void:
	var sim := Game.sim
	var ws := BottleneckAnalyzer.warnings(sim)
	if ws.is_empty():
		warn_panel.visible = false
		warn_station = -1
		return
	ws.sort_custom(func(a, b): return int(a["severity"]) > int(b["severity"]))
	var w: Dictionary = ws[0]
	warn_station = int(w["station"])
	var name := Loc.t(String(sim.sdef(warn_station)["name_key"])) if warn_station >= 0 else ""
	warn_label.text = "⚠ " + Loc.t(String(w["key"]), [name]) if ThemeDB.fallback_font.has_char(0x26A0) else "! " + Loc.t(String(w["key"]), [name])
	var sev := int(w["severity"])
	var col := Color(0.75, 0.22, 0.17, 0.93) if sev >= 2 else (Color(0.83, 0.33, 0.0, 0.93) if sev == 1 else Color(0.55, 0.38, 0.05, 0.93))
	warn_panel.add_theme_stylebox_override("panel", UIKit.style(col, 20, Color.TRANSPARENT, 0, 14))
	warn_panel.visible = true


func quest_text(q: Dictionary) -> String:
	var sim := Game.sim
	var t := String(q.get("type", ""))
	var st_name := ""
	if q.has("station"):
		for i in sim.station_count():
			if String(sim.sdef(i)["id"]) == String(q["station"]):
				st_name = Loc.t(String(sim.sdef(i)["name_key"]))
	match t:
		"produce":
			return Loc.t("quest.produce", [BigNum.fmt(float(q["count"])), Loc.t(String(sim.def["resources"][String(q["resource"])]["name_key"]))])
		"sell":
			return Loc.t("quest.sell", [BigNum.fmt(float(q["count"]))])
		"automate", "unlock":
			return Loc.t("quest." + t, [st_name])
		"station_level":
			return Loc.t("quest.station_level", [st_name, int(q["level"])])
		"earn_total":
			return Loc.t("quest.earn_total", [BigNum.money(float(q["amount"]))])
		"warehouse_level":
			return Loc.t("quest.warehouse_level", [Loc.t("up.warehouse_" + String(q["category"])), int(q["level"])])
		"grid_level":
			return Loc.t("quest.grid_level", [int(q["level"])])
		"resolve_bottleneck":
			return Loc.t("quest.resolve_bottleneck", [int(q["count"])])
	return String(q.get("id", ""))


func _refresh_quest() -> void:
	var q := Game.quests.current()
	if q.is_empty():
		quest_card.visible = false
		return
	quest_card.visible = true
	var p := Game.quests.progress(q, Game.sim)
	quest_label.text = quest_text(q) + "   " + Loc.t("q.reward", [BigNum.money(float(q.get("reward", 0)))])
	quest_bar.max_value = float(p[1])
	quest_bar.value = minf(float(p[0]), float(p[1]))
	quest_claim.visible = Game.quests.can_claim(Game.sim)
	quest_claim.text = Loc.t("q.claim")


# ---------------------------------------------------------------- tabs

func _show_tab(kind: String, force: bool = false) -> void:
	_close_sheet()
	if content != null:
		content.queue_free()
		content = null
	_refreshers.clear()
	if kind == "factory" or (kind == content_kind and not force and kind != ""):
		content_kind = ""
		_style_nav("factory")
		return
	content_kind = kind
	_style_nav(kind)
	content = UIKit.panel(Color(0.12, 0.15, 0.21, 0.97), 28, 20)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_top = TOP_H + _top_inset + 10
	content.offset_bottom = -NAV_H - 10
	content.offset_left = 14
	content.offset_right = -14
	root.add_child(content)
	root.move_child(content, modal_layer.get_index())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)
	match kind:
		"upgrades":
			_build_upgrades(list)
		"quests":
			_build_quests(list)
	_refresh()


func _section(list: VBoxContainer, title: String) -> void:
	list.add_child(UIKit.label(title, 40, UIKit.ACCENT))


func _build_upgrades(list: VBoxContainer) -> void:
	var sim := Game.sim
	# production analysis card (real analytic computation)
	_section(list, Loc.t("up.analysis"))
	var card := UIKit.panel(UIKit.PANEL_LIGHT, 22, 18)
	var cl := UIKit.label("", 30)
	card.add_child(cl)
	list.add_child(card)
	_refreshers.append(func():
		var a := BottleneckAnalyzer.analyze(sim)
		var res_name := Loc.t(String(sim.def["resources"][String(a["end_resource"])]["name_key"]))
		var b := int(a["bottleneck"])
		var lines := [Loc.t("panel.sells", [res_name, BigNum.money(sim.price(String(a["end_resource"])))]),
			Loc.t("up.throughput", [BigNum.fmt(float(a["throughput"]) * 60.0), res_name])]
		if b >= 0:
			lines.append(Loc.t("up.bottleneck_line", [Loc.t(String(sim.sdef(b)["name_key"]))]))
		lines.append(Loc.t("up.demand", [BigNum.fmt(sim.energy_demand), BigNum.fmt(sim.energy_capacity)]))
		lines.append(Loc.t("panel.sells_multi"))
		cl.text = "\n".join(lines))

	_section(list, Loc.t("up.machines"))
	for i in sim.station_count():
		if sim.stations[i]["unlocked"]:
			list.add_child(_machine_row(i))
	var nl := sim.next_locked_index()
	if nl >= 0:
		list.add_child(_unlock_row(nl))

	_section(list, Loc.t("up.infra"))
	# raw storage is not offered as an upgrade in V0.1: demand-driven supply
	# keeps raw stock small, so a bigger raw store would not raise output.
	for cat in ["wip", "finished"]:
		list.add_child(_warehouse_row(cat))
	list.add_child(_grid_row())


func _row_shell(title: String) -> Array:
	var p := UIKit.panel(UIKit.PANEL_LIGHT, 22, 18)
	var h := HBoxContainer.new()
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	var t := UIKit.label(title, 32, Color.WHITE)
	v.add_child(t)
	var sub := UIKit.label("", 26, UIKit.MUTED)
	v.add_child(sub)
	return [p, h, v, t, sub]


func _machine_row(i: int) -> Control:
	var sim := Game.sim
	var shell := _row_shell(Loc.t(String(sim.sdef(i)["name_key"])))
	var p: PanelContainer = shell[0]
	var h: HBoxContainer = shell[1]
	var t: Label = shell[3]
	var sub: Label = shell[4]
	var btn := UIKit.button("", func(): Game.upgrade_station(i), UIKit.ACCENT, 30, 96)
	btn.custom_minimum_size.x = 300
	h.add_child(btn)
	p.gui_input.connect(func(e):
		if _is_click(e):
			_open_sheet(i))
	_refreshers.append(func():
		var lv := int(sim.stations[i]["level"])
		var a := BottleneckAnalyzer.analyze(sim)
		var is_b := int(a["bottleneck"]) == i
		t.text = Loc.t(String(sim.sdef(i)["name_key"])) + "  Lv %d" % lv + ("  · " + Loc.t("panel.bottleneck") if is_b else "")
		t.add_theme_color_override("font_color", UIKit.WARN if is_b else Color.WHITE)
		var gt := _gain_text(i)
		sub.text = Loc.t("status." + String(sim.stations[i]["status"])) + " · " + String(gt[0])
		sub.add_theme_color_override("font_color", gt[1] if gt[1] != UIKit.MUTED else UIKit.MUTED)
		if lv >= sim.level_cap():
			btn.text = Loc.t("panel.max")
			btn.disabled = true
		else:
			btn.text = BigNum.money(sim.upgrade_cost(i))
			btn.disabled = not sim.can_upgrade(i))
	return p


func _unlock_row(i: int) -> Control:
	var sim := Game.sim
	var shell := _row_shell(Loc.t("up.next_station") + ": " + Loc.t(String(sim.sdef(i)["name_key"])))
	var p: PanelContainer = shell[0]
	var h: HBoxContainer = shell[1]
	var sub: Label = shell[4]
	var btn := UIKit.button("", func(): Game.unlock_station(i), UIKit.GOOD, 30, 96)
	btn.custom_minimum_size.x = 300
	h.add_child(btn)
	_refreshers.append(func():
		var out_res := String(sim.sdef(i)["output"].keys()[0])
		sub.text = Loc.t("panel.sells", [Loc.t(String(sim.def["resources"][out_res]["name_key"])), BigNum.money(sim.price(out_res))]) \
			+ "\n" + _unlock_gain_text(i)
		btn.text = Loc.t("panel.unlock") + " " + BigNum.money(sim.unlock_cost(i))
		btn.disabled = not sim.can_unlock(i))
	return p


func _warehouse_row(cat: String) -> Control:
	var sim := Game.sim
	var shell := _row_shell(Loc.t("up.warehouse_" + cat))
	var h: HBoxContainer = shell[1]
	var t: Label = shell[3]
	var sub: Label = shell[4]
	var btn := UIKit.button("", func(): Game.upgrade_warehouse(cat), UIKit.ACCENT, 30, 96)
	btn.custom_minimum_size.x = 300
	h.add_child(btn)
	_refreshers.append(func():
		var lv := int(sim.warehouse_levels[cat])
		t.text = Loc.t("up.warehouse_" + cat) + "  Lv %d" % lv
		sub.text = Loc.t("up.capacity", [BigNum.fmt(EconomyRules.warehouse_capacity(cat, lv, sim.econ)), BigNum.fmt(EconomyRules.warehouse_capacity(cat, lv + 1, sim.econ))])
		if lv >= sim.warehouse_max_level():
			btn.text = Loc.t("panel.max")
			btn.disabled = true
		else:
			btn.text = BigNum.money(sim.warehouse_upgrade_cost(cat))
			btn.disabled = not sim.can_upgrade_warehouse(cat))
	return shell[0]


func _grid_row() -> Control:
	var sim := Game.sim
	var shell := _row_shell(Loc.t("up.grid"))
	var h: HBoxContainer = shell[1]
	var t: Label = shell[3]
	var sub: Label = shell[4]
	var btn := UIKit.button("", func(): Game.upgrade_grid(), UIKit.ACCENT, 30, 96)
	btn.custom_minimum_size.x = 300
	h.add_child(btn)
	_refreshers.append(func():
		t.text = Loc.t("up.grid") + "  Lv %d" % sim.grid_level
		var gain := BottleneckAnalyzer.predict_delta_per_min(sim, {"grid_level": sim.grid_level + 1})
		sub.text = Loc.t("up.kw", [BigNum.fmt(EconomyRules.grid_capacity(sim.grid_level, sim.econ)), BigNum.fmt(EconomyRules.grid_capacity(sim.grid_level + 1, sim.econ))]) \
			+ "\n" + Loc.t("up.demand", [BigNum.fmt(sim.energy_demand), BigNum.fmt(sim.energy_capacity)]) \
			+ ("\n" + Loc.t("panel.gain", [BigNum.money(gain)]) if gain > 0.0001 else "")
		btn.text = BigNum.money(sim.grid_upgrade_cost())
		btn.disabled = not sim.can_upgrade_grid())
	return shell[0]


func _build_quests(list: VBoxContainer) -> void:
	var qt := Game.quests
	_section(list, Loc.t("q.title"))
	var q := qt.current()
	if q.is_empty():
		list.add_child(UIKit.label(Loc.t("q.all_done"), 34, UIKit.GOOD))
	else:
		var card := UIKit.panel(UIKit.PANEL_LIGHT, 22, 20)
		var v := VBoxContainer.new()
		card.add_child(v)
		v.add_child(UIKit.label(quest_text(q), 36, Color.WHITE))
		var pl := UIKit.label("", 28, UIKit.MUTED)
		v.add_child(pl)
		var bar := UIKit.progress(0, 1, UIKit.BLUE, 22)
		v.add_child(bar)
		var claim := UIKit.button(Loc.t("q.claim"), func():
			Game.claim_quest()
			_show_tab("quests", true), UIKit.GOOD)
		v.add_child(claim)
		list.add_child(card)
		_refreshers.append(func():
			var p := qt.progress(q, Game.sim)
			pl.text = Loc.t("q.progress", [BigNum.fmt(minf(float(p[0]), float(p[1]))), BigNum.fmt(float(p[1]))]) + "   " + Loc.t("q.reward", [BigNum.money(float(q.get("reward", 0)))])
			bar.max_value = float(p[1])
			bar.value = minf(float(p[0]), float(p[1]))
			claim.disabled = not qt.can_claim(Game.sim))
		# upcoming
		for k in range(qt.main_index + 1, mini(qt.main_index + 4, qt.quests.size())):
			list.add_child(UIKit.label("• " + quest_text(qt.quests[k]), 28, UIKit.MUTED))
	list.add_child(UIKit.label(Loc.t("q.completed", [qt.completed.size()]), 28, UIKit.MUTED))


# ---------------------------------------------------------------- machine sheet

func _on_station_tapped(i: int) -> void:
	var sim := Game.sim
	if not sim.stations[i]["unlocked"]:
		_open_sheet(i)
		return
	# a tap on a manual station operates it directly (core early-game loop)
	if not sim.stations[i]["automated"]:
		Game.tap_station(i)
		view.add_effect(view.world_pos(view._slot_of(i, sim)) + Vector2(0, -60), "ring", "", UIKit.ACCENT)
		if sheet_station == i:
			return
	_open_sheet(i)


func _close_sheet() -> void:
	if sheet != null:
		sheet.queue_free()
		sheet = null
	sheet_station = -1
	view.selected_station = -1
	_sheet_refreshers.clear()


func _open_sheet(i: int) -> void:
	if content != null:
		_show_tab("factory")
	_close_sheet()
	var sim := Game.sim
	sheet_station = i
	view.selected_station = i
	view.focus_station(i)
	sheet = UIKit.panel(Color(0.12, 0.15, 0.21, 0.97), 32, 26)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sheet.offset_bottom = -NAV_H - 8
	sheet.offset_left = 12
	sheet.offset_right = -12
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(sheet)
	root.move_child(sheet, modal_layer.get_index())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	sheet.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UIKit.label(Loc.t(String(sim.sdef(i)["name_key"])), 44, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := UIKit.button("×", _close_sheet, UIKit.PANEL_LIGHT, 44, 80)
	close.custom_minimum_size.x = 90
	head.add_child(close)

	if not sim.stations[i]["unlocked"]:
		var out_res := String(sim.sdef(i)["output"].keys()[0])
		var info := UIKit.label("", 30, UIKit.TEXT)
		v.add_child(info)
		var ub := UIKit.button("", func():
			if Game.unlock_station(i):
				_open_sheet(i), UIKit.GOOD)
		v.add_child(ub)
		_sheet_refreshers.append(func():
			info.text = Loc.t("panel.sells", [Loc.t(String(sim.def["resources"][out_res]["name_key"])), BigNum.money(sim.price(out_res))]) \
				+ "\n" + _unlock_gain_text(i)
			ub.text = Loc.t("panel.unlock") + " " + BigNum.money(sim.unlock_cost(i))
			ub.disabled = not sim.can_unlock(i))
		_refresh()
		return

	var lv_label := UIKit.label("", 30, UIKit.ACCENT)
	v.add_child(lv_label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	var vals := {}
	for key in ["panel.status", "panel.rate", "panel.next", "panel.energy", "panel.automation", "panel.stock"]:
		var k := UIKit.label(Loc.t(key), 28, UIKit.MUTED)
		k.autowrap_mode = TextServer.AUTOWRAP_OFF
		grid.add_child(k)
		var val := UIKit.label("", 28, Color.WHITE)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(val)
		vals[key] = val
	var gain_label := UIKit.label("", 30, UIKit.GOOD)
	v.add_child(gain_label)
	var buttons := HBoxContainer.new()
	v.add_child(buttons)
	var work_btn := UIKit.button(Loc.t("panel.work"), func():
		Game.tap_station(i)
		view.add_effect(view.world_pos(view._slot_of(i, sim)) + Vector2(0, -60), "ring", "", UIKit.ACCENT), UIKit.BLUE)
	work_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(work_btn)
	var auto_btn := UIKit.button("", func(): Game.automate_station(i), UIKit.GOOD)
	auto_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(auto_btn)
	var up_row := HBoxContainer.new()
	v.add_child(up_row)
	var up1 := UIKit.button("", func(): Game.upgrade_station(i, 1), UIKit.ACCENT, 34, 110)
	up1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up1.size_flags_stretch_ratio = 2.0
	up_row.add_child(up1)
	var up10 := UIKit.button("", func(): Game.upgrade_station(i, _bulk_count(i)), Color("#d35400"), 28, 110)
	up10.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up_row.add_child(up10)

	_sheet_refreshers.append(func():
		var d: Dictionary = sim.sdef(i)
		var st: Dictionary = sim.stations[i]
		var lv := int(st["level"])
		lv_label.text = Loc.t("panel.level", [lv, Loc.t(EconomyRules.tier_key(lv, sim.econ))])
		vals["panel.status"].text = Loc.t("status." + String(st["status"]))
		var unit := _unit_name(i)
		var per_min := sim.station_rate(i) * _units_per_cycle(i) * 60.0
		var next_min := sim.station_rate(i, mini(lv + 1, sim.level_cap())) * _units_per_cycle(i) * 60.0
		vals["panel.rate"].text = Loc.t("panel.rate_value", [BigNum.fmt(per_min), unit])
		vals["panel.next"].text = Loc.t("panel.rate_value", [BigNum.fmt(next_min), unit]) if lv < sim.level_cap() else Loc.t("panel.max")
		vals["panel.energy"].text = "%s kW" % BigNum.fmt(sim.station_energy(i)) if float(d.get("energy_kw", 0)) > 0 else "—"
		vals["panel.automation"].text = Loc.t("panel.automated") if st["automated"] else Loc.t("panel.manual")
		var outs := sim.station_outputs(i)
		var stock_res := String(outs.keys()[0]) if not outs.is_empty() else sim.end_resource()
		vals["panel.stock"].text = "%s %s / %s" % [BigNum.fmt(floor(float(sim.buffers[stock_res]))), Loc.t(String(sim.def["resources"][stock_res]["name_key"])), BigNum.fmt(sim.capacity(stock_res))]
		if not st["automated"]:
			var ga := BottleneckAnalyzer.predict_delta_per_min(sim, {"automate": i})
			gain_label.text = Loc.t("panel.gain", [BigNum.money(ga)]) + "  (" + Loc.t("panel.automate") + ")"
			gain_label.add_theme_color_override("font_color", UIKit.GOOD)
		else:
			var gt := _gain_text(i)
			gain_label.text = String(gt[0])
			gain_label.add_theme_color_override("font_color", gt[1])
		work_btn.visible = not st["automated"]
		auto_btn.visible = not st["automated"]
		auto_btn.text = Loc.t("panel.automate") + " " + BigNum.money(sim.automation_cost(i))
		auto_btn.disabled = not sim.can_automate(i)
		if lv >= sim.level_cap():
			up1.text = Loc.t("panel.max")
			up1.disabled = true
			up10.visible = false
		else:
			up1.text = Loc.t("panel.upgrade") + "  " + BigNum.money(sim.upgrade_cost(i))
			up1.disabled = not sim.can_upgrade(i)
			var n := _bulk_count(i)
			up10.visible = n > 1
			up10.text = Loc.t("panel.upgrade_x", [n]) + "\n" + BigNum.money(sim.upgrade_cost(i, n))
			up10.disabled = not sim.can_upgrade(i, n))
	_refresh()


## Explains the real effect of upgrading station i (single, shared
## bottleneck group, or bundled with the power it needs). [text, color]
func _gain_text(i: int) -> Array:
	var sim := Game.sim
	var gain := BottleneckAnalyzer.predict_station_upgrade(sim, i)
	if gain > 0.0001:
		return [Loc.t("panel.gain", [BigNum.money(gain)]), UIKit.GOOD]
	var wp := BottleneckAnalyzer.predict_upgrade_with_power(sim, i)
	if int(wp["grid_levels"]) > 0 and float(wp["gain"]) > 0.0001:
		return [Loc.t("panel.gain_power", [BigNum.money(float(wp["gain"])), int(wp["grid_levels"])]), UIKit.WARN]
	var a := BottleneckAnalyzer.analyze(sim)
	if a["bottleneck_group"].has(i) and a["bottleneck_group"].size() > 1:
		var g := BottleneckAnalyzer.predict_group_upgrade(sim)
		if float(g["gain"]) > 0.0001:
			return [Loc.t("panel.gain_shared", [BigNum.money(float(g["gain"])), g["stations"].size()]), UIKit.WARN]
	if gain < -0.0001:
		return [Loc.t("panel.gain_negative", [BigNum.money(gain)]), UIKit.BAD]
	return [Loc.t("panel.gain_none"), UIKit.MUTED]


func _unlock_gain_text(i: int) -> String:
	var sim := Game.sim
	var d := BottleneckAnalyzer.predict_delta_per_min(sim, {"unlock": i, "automate": i})
	if d > 0.0001:
		return Loc.t("panel.gain", [BigNum.money(d)])
	var wp := BottleneckAnalyzer.predict_with_power(sim, {"unlock": i, "automate": i})
	if int(wp["grid_levels"]) > 0 and float(wp["gain"]) > 0.0001:
		return Loc.t("panel.gain_power", [BigNum.money(float(wp["gain"])), int(wp["grid_levels"])])
	return ""


## Largest affordable bulk upgrade up to the next milestone (max 10).
func _bulk_count(i: int) -> int:
	var sim := Game.sim
	var lv := int(sim.stations[i]["level"])
	var n := mini(10, sim.level_cap() - lv)
	return maxi(n, 1)


func _units_per_cycle(i: int) -> float:
	var sim := Game.sim
	var outs := sim.station_outputs(i)
	if outs.is_empty():
		return 1.0
	return float(outs.values()[0])


func _unit_name(i: int) -> String:
	var sim := Game.sim
	var outs := sim.station_outputs(i)
	var res := String(outs.keys()[0]) if not outs.is_empty() else sim.end_resource()
	return Loc.t(String(sim.def["resources"][res]["name_key"]))


# ---------------------------------------------------------------- modals

func _modal(build: Callable) -> PanelContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim)
	var p := UIKit.panel(Color(0.14, 0.18, 0.26, 1.0), 32, 32)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(900, 0)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	p.add_child(v)
	build.call(v, func(): dim.queue_free())
	p.position = (root.get_viewport_rect().size - p.get_combined_minimum_size()) * 0.5
	p.resized.connect(func(): p.position = (root.get_viewport_rect().size - p.size) * 0.5)
	return p


func _show_offline(rep: Dictionary) -> void:
	_modal(func(v: VBoxContainer, close: Callable):
		v.add_child(UIKit.label(Loc.t("off.title"), 50, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.label(Loc.t("off.away", [BigNum.duration(float(rep.get("raw_seconds", rep["seconds"])))]), 32))
		if rep.get("capped", false):
			v.add_child(UIKit.label(Loc.t("off.capped", [int(float(Config.economy["offline"]["max_hours"]))]), 28, UIKit.MUTED))
		v.add_child(UIKit.label(Loc.t("off.produced", [BigNum.fmt(float(rep["units_sold"]))]), 32))
		v.add_child(UIKit.label(Loc.t("off.eff", [int(float(rep["efficiency"]) * 100.0)]), 28, UIKit.MUTED))
		v.add_child(UIKit.label(Loc.t("off.earned", [BigNum.money(float(rep["cash_gained"]))]), 46, UIKit.GOOD, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.button(Loc.t("off.collect"), func():
			Game.claim_offline()
			close.call(), UIKit.GOOD, 38, 110)))


func _show_settings() -> void:
	_modal(func(v: VBoxContainer, close: Callable):
		v.add_child(UIKit.label(Loc.t("set.title"), 50, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.label(Loc.t("set.language"), 30, UIKit.MUTED))
		var lh := HBoxContainer.new()
		v.add_child(lh)
		for code in [["tr", "Türkçe"], ["en", "English"]]:
			var c: String = code[0]
			var b := UIKit.button(code[1], func():
				Game.set_setting("lang", c)
				close.call()
				_show_settings(), UIKit.ACCENT if Loc.lang == c else UIKit.PANEL_LIGHT)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lh.add_child(b)
		v.add_child(_toggle_row("set.vibration", "vibration"))
		v.add_child(_toggle_row("set.low_perf", "low_perf"))
		v.add_child(UIKit.label(Loc.t("set.sound_note"), 26, UIKit.MUTED))
		if OS.is_debug_build():
			v.add_child(UIKit.button(Loc.t("set.dev"), func():
				close.call()
				_show_dev(), Color("#8e44ad")))
		v.add_child(UIKit.button(Loc.t("set.reset"), func():
			close.call()
			_confirm_reset(), UIKit.BAD))
		v.add_child(UIKit.label(Loc.t("set.version", [ProjectSettings.get_setting("application/config/version", "0.1.0")]), 24, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.button(Loc.t("panel.close"), close, UIKit.PANEL_LIGHT)))


func _toggle_row(loc_key: String, setting: String) -> Control:
	var h := HBoxContainer.new()
	var l := UIKit.label(Loc.t(loc_key), 32)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var on: bool = bool(Game.settings.get(setting, false))
	var b := UIKit.button(Loc.t("set.on") if on else Loc.t("set.off"), func(): pass, UIKit.GOOD if on else UIKit.PANEL_LIGHT, 30, 84)
	b.custom_minimum_size.x = 200
	b.pressed.connect(func():
		var nv := not bool(Game.settings.get(setting, false))
		Game.set_setting(setting, nv)
		if setting == "low_perf":
			view.low_perf = nv
		b.text = Loc.t("set.on") if nv else Loc.t("set.off")
		UIKit.tint(b, UIKit.GOOD if nv else UIKit.PANEL_LIGHT))
	h.add_child(b)
	return h


func _confirm_reset() -> void:
	_modal(func(v: VBoxContainer, close: Callable):
		v.add_child(UIKit.label(Loc.t("set.reset_confirm"), 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.button(Loc.t("set.yes"), func():
			Game.reset_game()
			_close_sheet()
			close.call(), UIKit.BAD))
		v.add_child(UIKit.button(Loc.t("set.no"), close, UIKit.PANEL_LIGHT)))


func _show_dev() -> void:
	if not OS.is_debug_build():
		return
	DevPanel.open(self)


func _on_language_changed() -> void:
	for k in nav_buttons.keys():
		nav_buttons[k]["label"].text = Loc.t(nav_buttons[k]["loc"])
	var reopen := sheet_station
	if content != null:
		_show_tab(content_kind, true)
	if reopen >= 0:
		_open_sheet(reopen)
	_refresh()
