class_name Hud
extends CanvasLayer
## On-screen interface, built in code. Big buttons so it works on a phone.

signal speed_selected(speed: int)
signal eat_pressed
signal rest_pressed
signal build_pressed(kind: int)
signal build_plan_pressed(kind: int)
signal cancel_pressed
signal center_pressed
signal zoom_pressed(factor: float)
signal restart_pressed
signal task_changed(task: String, delta: int, base: Vector2i, species: String)
signal craft_ordered(recipe: String, count: int)
signal drink_pressed
signal heal_pressed
signal craft_pressed(recipe: String, count: int)
signal fight_pressed
signal plagues_pressed
signal arsenal_pressed
signal dismount_pressed
signal recall_pressed
signal research_pressed(tech: String)
signal research_queued(tech: String)
signal save_pressed
signal send_save_pressed
signal plan_pressed(kind: int)
signal resume_plans_pressed
signal cancel_plans_pressed
signal complex_pressed
signal complex_removed(name: String)
signal complex_opened(name: String)
signal complex_type_chosen(type: String)
signal whistle_pressed
signal empire_pressed
signal edicts_pressed
signal map_pressed
signal new_game_pressed

const MAX_MESSAGES := 3
## Every message is also kept in the log ("Bitácora"), saved with the game.
const MAX_HISTORY := 300
## Messages shown in a warning color in the log.
const ALERT_WORDS := ["guerrer", "ataca", "incursi", "lamentar", "sangre", "guerra", "muere", "murió", "Moriste", "herida", "fiebre", "plaga", "roban", "huye"]
## Messages fade away after this many seconds.
const MESSAGE_SECONDS := 12.0
const BAR_COLORS := {
	"health": Color("d6453d"), "food": Color("e0913a"),
	"water": Color("3f8fe0"), "energy": Color("e6cf3f"),
}
const BAR_NAMES := {"health": "Salud", "food": "Comida", "water": "Agua", "energy": "Energía"}
## Tap a bar to act on it.
const BAR_HINTS := {"health": "toca: curar", "food": "toca: comer", "water": "toca: beber", "energy": "toca: descansar"}

var _fight_btn: Control
var _dismount_btn: Control
var _recall_btn: Control
var _bars := {}
var _inv_bar: PanelContainer
var _inv_flow: HFlowContainer
var _inv_ids := ""
var _inv_labels := {}
var _inv_sig := ""
var _stats_panel: PanelContainer
var _clock_box: VBoxContainer
var _top := -1.0
var _status_label: Label
var _clock_label: Label
var _speed_buttons: Array[Button] = []
var _build_text := ""
var _log: Label
var _messages: Array[String] = []
var _message_times: Array[float] = []
## Log of everything that was said: [{"d": day, "h": "HH:MM", "t": text}], oldest first.
var history: Array = []
var _clock_day := 1
var _clock_hm := ""
var _hint_box: HBoxContainer
var _hint: Label
var _game_over: PanelContainer
var _game_over_label: Label
var _monkey_box: PanelContainer
var _monkey_label: Label
var _task_labels := {}
var _census: PanelContainer
var _colony: Colony
var _task_base := Vector2i(-1, -1)
var _task_species := ""
## Count labels of the open jobs window, refreshed in place (no rebuild,
## so the list keeps its scroll position).
var _task_counts := {}
## Task name labels of the open jobs window (they show how many are bound to complexes).
var _task_names := {}
var _census_label: Label
var _popup: ColorRect
var _popup_panel: PanelContainer
var _popup_title: Label
var _popup_scroll: ScrollContainer
var _popup_more: Label
var _popup_box: VBoxContainer
var _player: Player
var _research: Research
var _world: World
var _complexes: Complexes
var _new_game_armed := 0.0
## Set when a long press on the map opened a window: that finger's release
## must not close it.
var keep_on_release := false


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font_size = 18
	root.theme = theme
	add_child(root)

	var bf := FileAccess.get_file_as_string("res://build.json")
	var bd = JSON.parse_string(bf) if bf != "" else null
	_build_text = "build %d" % int(bd.get("build", 0)) if typeof(bd) == TYPE_DICTIONARY else ""
	_build_inventory(root)
	_build_stats(root)
	_build_clock(root)
	_build_actions(root)
	_build_log(root)
	_build_hint(root)
	_build_monkeys(root)
	_build_census(root)
	_build_popup(root)
	_build_game_over(root)


## Resources across the top of the screen, each with its icon. Tap it to
## see the full list with names.
func _build_inventory(root: Control) -> void:
	_inv_bar = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.05, 0.04, 0.82)
	bg.set_content_margin_all(4)
	bg.content_margin_left = 8
	_inv_bar.add_theme_stylebox_override("panel", bg)
	_inv_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_inv_bar.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_open_inventory())
	root.add_child(_inv_bar)
	_inv_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_inv_flow = HFlowContainer.new()
	_inv_flow.add_theme_constant_override("h_separation", 14)
	_inv_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inv_bar.add_child(_inv_flow)


func _inv_items(p: Player) -> Array:
	var out := []
	for id in Items.ORDER:
		if p.inv.get(id, 0) > 0 or id in ["wood", "stone", "fruit"]:
			out.append(id)
	return out


func _refresh_inventory(p: Player) -> void:
	var items := _inv_items(p)
	var sig := ""
	for id in items:
		sig += "%s:%d," % [id, p.inv.get(id, 0)]
	if sig == _inv_sig:
		return
	_inv_sig = sig
	# Same things, new numbers: just the numbers change (no rebuilding).
	var ids := ",".join(items)
	if ids == _inv_ids:
		for id in items:
			_inv_labels[id].text = str(p.inv.get(id, 0))
		return
	_inv_ids = ids
	_inv_labels.clear()
	for c in _inv_flow.get_children():
		c.queue_free()
	for id in items:
		var cell := HBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation", 3)
		var icon := TextureRect.new()
		icon.texture = ItemIcons.get_icon(id)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(24, 24)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(icon)
		var n := Label.new()
		n.text = str(p.inv.get(id, 0))
		n.add_theme_font_size_override("font_size", 17)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(n)
		_inv_labels[id] = n
		_inv_flow.add_child(cell)


func _open_inventory() -> void:
	if _player == null:
		return
	var box := _open_popup("Inventario")
	for id in _inv_items(_player):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var icon := TextureRect.new()
		icon.texture = ItemIcons.get_icon(id)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(32, 32)
		row.add_child(icon)
		var l := Label.new()
		l.text = "%s: %d" % [Items.label(id), _player.inv.get(id, 0)]
		l.add_theme_font_size_override("font_size", 19)
		row.add_child(l)
		box.add_child(row)
	_close_row(box)


## Keeps the panels below the inventory bar (it may wrap to more rows).
func _layout_top() -> void:
	var top := _inv_bar.size.y + 4.0
	_log.position = Vector2(8, top + _stats_panel.size.y + 6)
	if is_equal_approx(top, _top):
		return
	_top = top
	_stats_panel.position.y = top
	_clock_box.offset_top = top
	_log.position = Vector2(8, top + _stats_panel.size.y + 6)
	_monkey_box.offset_top = top + 110.0


func _build_stats(root: Control) -> void:
	var panel := PanelContainer.new()
	_stats_panel = panel
	panel.position = Vector2(8, 8)
	root.add_child(panel)
	var vb := VBoxContainer.new()
	panel.add_child(vb)
	for key in ["health", "food", "water", "energy"]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var k: String = key
		row.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_bar_tapped(k))
		vb.add_child(row)
		var name := Label.new()
		name.text = BAR_NAMES[key]
		name.custom_minimum_size = Vector2(86, 0)
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(170, 20)
		bar.show_percentage = false
		bar.max_value = 100
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = BAR_COLORS[key]
		bar.add_theme_stylebox_override("fill", fill)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		_bars[key] = bar
		var hint := Label.new()
		hint.text = BAR_HINTS[key]
		hint.add_theme_font_size_override("font_size", 12)
		hint.add_theme_color_override("font_color", Color("9a9a9a"))
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(hint)
	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", Color("c9c9c9"))
	vb.add_child(_status_label)


func _build_clock(root: Control) -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(box)
	_clock_label = Label.new()
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_label.add_theme_font_size_override("font_size", 22)
	_shadow(_clock_label)
	box.add_child(_clock_label)
	var speeds := HBoxContainer.new()
	box.add_child(speeds)
	var mapb := _button("Mapa", Vector2(72, 48))
	mapb.pressed.connect(func() -> void: map_pressed.emit())
	speeds.add_child(mapb)
	var menu := _button("Menú", Vector2(72, 48))
	menu.pressed.connect(_open_menu)
	speeds.add_child(menu)
	var group := ButtonGroup.new()
	for s in [0, 1, 2, 3]:
		var b := _button("||" if s == 0 else "x%d" % s, Vector2(56, 48))
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(func() -> void: speed_selected.emit(s))
		speeds.add_child(b)
		_speed_buttons.append(b)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_clock_box = box


func bind(p: Player, r: Research, w: World, cx: Complexes) -> void:
	_player = p
	_research = r
	_world = w
	_complexes = cx


func _bar_tapped(key: String) -> void:
	match key:
		"health":
			heal_pressed.emit()
		"food":
			eat_pressed.emit()
		"water":
			drink_pressed.emit()
		"energy":
			rest_pressed.emit()


## Round icon button with its name underneath.
func _round_button(icon: String, label: String, color: Color) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 0)
	var b := Button.new()
	b.icon = UiIcons.get_icon(icon)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(72, 72)
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", 40)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.35 if st == "pressed" else 0.0)
		sb.set_corner_radius_all(36)
		sb.border_color = Color(0, 0, 0, 0.5)
		sb.set_border_width_all(2)
		sb.set_content_margin_all(14)
		b.add_theme_stylebox_override(st, sb)
	col.add_child(b)
	var l := Label.new()
	l.text = label
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 14)
	_shadow(l)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(l)
	col.set_meta("button", b)
	return col


## Main actions as round buttons at the bottom right, under the thumb.
## Eat, drink, heal and rest are done by tapping the bars.
func _build_actions(root: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bar)
	_fight_btn = _round_button("fight", "¡Pelear!", Color(0.7, 0.12, 0.1, 0.92))
	(_fight_btn.get_meta("button") as Button).pressed.connect(func() -> void: fight_pressed.emit())
	_fight_btn.visible = false
	bar.add_child(_fight_btn)
	_dismount_btn = _round_button("center", "Bajar", Color(0.45, 0.3, 0.15, 0.92))
	(_dismount_btn.get_meta("button") as Button).icon = UiIcons.get_icon("horse")
	(_dismount_btn.get_meta("button") as Button).pressed.connect(func() -> void: dismount_pressed.emit())
	_dismount_btn.visible = false
	bar.add_child(_dismount_btn)
	_recall_btn = _round_button("work", "Al trabajo", Color(0.15, 0.35, 0.2, 0.92))
	(_recall_btn.get_meta("button") as Button).pressed.connect(func() -> void: recall_pressed.emit())
	_recall_btn.visible = false
	bar.add_child(_recall_btn)
	var base := Color(0.1, 0.12, 0.1, 0.85)
	for spec in [
		["center", "Centrar", func() -> void: center_pressed.emit()],
		["build", "Construir", _open_build],
		["craft", "Fabricar", _open_craft],
		["research", "Investigar", _open_research],
	]:
		var rb := _round_button(spec[0], spec[1], base)
		(rb.get_meta("button") as Button).pressed.connect(spec[2])
		bar.add_child(rb)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	# Zoom buttons (also on the phone, besides pinching with two fingers).
	if _colony != null:
		var zoom := VBoxContainer.new()
		root.add_child(zoom)
		var zin := _button("+", Vector2(48, 44))
		zin.pressed.connect(func() -> void: zoom_pressed.emit(1.25))
		zoom.add_child(zin)
		var zout := _button("-", Vector2(48, 44))
		zout.pressed.connect(func() -> void: zoom_pressed.emit(0.8))
		zoom.add_child(zout)
		zoom.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		zoom.grow_vertical = Control.GROW_DIRECTION_BEGIN
		zoom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
		zoom.offset_bottom -= 104
		zoom.offset_top -= 104


## Messages under your stat bars (top left), on a dark box, easy to read.
func _build_log(root: Control) -> void:
	_log = Label.new()
	_log.add_theme_font_size_override("font_size", 16)
	# Tap the messages to open the whole log.
	_log.mouse_filter = Control.MOUSE_FILTER_STOP
	_log.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			open_history())
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size = Vector2(440, 0)
	_log.size = Vector2(440, 0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.03, 0.02, 0.78)
	bg.set_content_margin_all(8)
	bg.set_corner_radius_all(4)
	_log.add_theme_stylebox_override("normal", bg)
	_log.add_theme_constant_override("line_spacing", 2)
	root.add_child(_log)
	_log.position = Vector2(8, 240)
	_log.visible = false


func _build_hint(root: Control) -> void:
	_hint_box = HBoxContainer.new()
	root.add_child(_hint_box)
	_hint = Label.new()
	_shadow(_hint)
	_hint_box.add_child(_hint)
	var cancel := _button("Cancelar", Vector2(110, 48))
	cancel.pressed.connect(func() -> void: cancel_pressed.emit())
	_hint_box.add_child(cancel)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	_hint_box.visible = false


## A small box at the right: who you have and a button that opens the
## jobs window (it used to be a tall panel that covered the buttons).
func _build_monkeys(root: Control) -> void:
	_monkey_box = PanelContainer.new()
	root.add_child(_monkey_box)
	var vb := VBoxContainer.new()
	_monkey_box.add_child(vb)
	_monkey_label = Label.new()
	_monkey_label.add_theme_font_size_override("font_size", 15)
	vb.add_child(_monkey_label)
	var row := HBoxContainer.new()
	vb.add_child(row)
	var jobs := _button("Trabajos", Vector2(120, 44))
	jobs.pressed.connect(_open_tasks)
	row.add_child(jobs)
	var whistle := _button("Silbar", Vector2(96, 44))
	whistle.pressed.connect(func() -> void: whistle_pressed.emit())
	row.add_child(whistle)
	_monkey_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_monkey_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_monkey_box.offset_top += 110
	_monkey_box.offset_bottom += 110
	_monkey_box.visible = false


const TASKS := [["fruit", "Fruta"], ["wood", "Madera"], ["fiber", "Fibra"], ["plants", "Plantas (hierbas, quina, resina)"], ["stone", "Minar"], ["build", "Construir"],
	["sow", "Sembrar"], ["reforest", "Reforestar"], ["craft", "Artesanos (fabrican)"], ["capture", "Brigada de captura"],
	["research", "Investigar"], ["hunt", "Cazar"], ["guard", "Guardia"],
	["breed_m", "Criar monos ♂"], ["breed_f", "Criar monos ♀"], ["breed_rm", "Criar Robustos ♂"], ["breed_rf", "Criar Robustos ♀"]]


func _refresh_task_counts() -> void:
	for t in _task_counts.keys():
		var l: Label = _task_counts[t]
		if is_instance_valid(l):
			l.text = str(_colony.task_count(t, _task_base, _task_species))
		var nl: Label = _task_names.get(t)
		if is_instance_valid(nl):
			nl.text = _task_label(t)


func _task_label(t: String) -> String:
	var text := t
	if t == Colony.ARMY_FOLLOW:
		return "Seguirte y pelear"
	if t.begins_with("craft:"):
		var rid := t.substr(6)
		if _colony.unlimited(rid):
			return "%s\n(sin límite; tienes %d)" % [_research.recipes[rid]["name"], _colony._stock_of(rid)]
		return "%s\n(hasta %d; tienes %d)" % [_research.recipes[rid]["name"], _colony.target_of(rid), _colony._stock_of(rid)]
	for k in TASKS:
		if k[0] == t:
			text = k[1]
	var bound := _colony.bound_count(t, _task_base, _task_species)
	return text + ("\n(%d en complejo)" % bound if bound > 0 else "")


## Jobs: how many do each task (- / +), per base, the census and the whistle.
func _open_tasks() -> void:
	open_tasks_for(_task_base)


func open_tasks_for(base: Vector2i) -> void:
	if _colony == null:
		return
	_task_base = base
	var keep := _popup_scroll.scroll_vertical if _popup.visible and _popup_title.text.begins_with("Trabajos") else 0
	var all := base == Vector2i(-1, -1)
	var army := base == Colony.ARMY
	var box := _open_popup("Trabajos" + ("" if all else " · " + _colony.base_name(base)))
	var bases := _colony.bases()
	if true:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		box.add_child(flow)
		var everywhere := _button("Todas", Vector2(0, 44))
		everywhere.disabled = all
		everywhere.pressed.connect(func() -> void: open_tasks_for(Vector2i(-1, -1)))
		flow.add_child(everywhere)
		for b in bases:
			if bases.size() < 2:
				break
			var bb := _button("%s (%d)" % [_colony.base_name(b), _colony.at_base(b).size()], Vector2(0, 44))
			bb.disabled = b == base
			var target: Vector2i = b
			bb.pressed.connect(func() -> void: open_tasks_for(target))
			flow.add_child(bb)
		# You as a base: the ones following you are your army.
		var ab := _button("⚔ Contigo · ejército (%d)" % _colony.followers().size(), Vector2(0, 44))
		ab.disabled = army
		ab.pressed.connect(func() -> void: open_tasks_for(Colony.ARMY))
		flow.add_child(ab)
		# Your realm: every village you've found, managed from here.
		var eb := _button("🏰 Reino", Vector2(0, 44))
		eb.pressed.connect(func() -> void:
			_popup.visible = false
			empire_pressed.emit())
		flow.add_child(eb)
		var db := _button("📜 Edictos", Vector2(0, 44))
		db.pressed.connect(func() -> void:
			_popup.visible = false
			edicts_pressed.emit())
		flow.add_child(db)
	var who := HFlowContainer.new()
	who.add_theme_constant_override("h_separation", 6)
	box.add_child(who)
	for sp in [["", "Cualquiera"], ["human", "Personas"], ["robust", "Robustos"], ["small", "Monos"]]:
		var wb := _button(sp[1], Vector2(0, 44))
		var spc: String = sp[0]
		wb.disabled = spc == _task_species
		wb.pressed.connect(func() -> void:
			_task_species = spc
			open_tasks_for(_task_base))
		who.add_child(wb)
	if army:
		_note(box, _colony.army_status(), Color("e6cf3f"))
		_note(box, "'Seguirte y pelear': + llama a un libre, - manda a uno a su base. En cada trabajo, + pone a uno de los que te escoltan a juntar eso a %d pasos de ti (te lo pasa directo al inventario), - lo regresa a escoltarte." % Colony.AWAY_RADIUS)
	elif all:
		_note(box, _monkey_label.text + ". Toca + para poner a alguien libre en esa tarea, - para quitarlo." + (
			" Elige una base arriba para mandar solo a los que viven ahí." if bases.size() > 1 else ""))
	else:
		var here := _colony.at_base(base)
		var c := {"human": 0, "robust": 0, "small": 0}
		for m in here:
			c[m.species] += 1
		_note(box, "Viven aquí: %d personas, %d Robustos, %d monos. Los + y - solo mueven a los de esta base (trabajan a %d casillas de ella)." % [
			c["human"], c["robust"], c["small"], Colony.WORK_RADIUS])
	var shown := 0
	_task_counts.clear()
	_task_names.clear()
	var rows: Array = TASKS.duplicate()
	if army:
		rows = [[Colony.ARMY_FOLLOW, "Seguirte y pelear"], ["fruit", "Fruta"], ["wood", "Madera"], ["fiber", "Fibra"],
			["stone", "Piedra"], ["plants", "Plantas"], ["hunt", "Cazar"], ["build", "Construir planos cerca de ti"]]
	# One row per thing you know how to make: artisans just for that.
	var crafting := false
	if not army and _colony.can_anyone("craft", base, _task_species):
		for rid in _research.available_recipes():
			rows.append(["craft:" + rid, _research.recipes[rid]["name"]])
	for task in rows:
		if (task[0] as String).begins_with("craft:") and not crafting:
			crafting = true
			_section(box, "Fabricar: cada quien hace una cosa")
			_note(box, "Pon gente a fabricar cada producto: lo hacen hasta tener la meta (500 de base; súbela en Fabricar) y vuelven cuando gastas. Usan tu material y su fogata, carbonera u horno cerca de su base.")
		# Only jobs that the chosen workers can actually do.
		if not _colony.can_anyone(task[0], base, _task_species) and _colony.task_count(task[0], base, _task_species) == 0:
			continue
		shown += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var name := Label.new()
		name.text = _task_label(task[0])
		_task_names[task[0]] = name
		name.custom_minimum_size = Vector2(160, 0)
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name)
		var t: String = task[0]
		var zero := _button("0", Vector2(52, 48))
		zero.pressed.connect(func() -> void:
			for k in _colony.task_count(t, _task_base, _task_species):
				task_changed.emit(t, -1, _task_base, _task_species)
			_refresh_task_counts())
		row.add_child(zero)
		var minus := _button("-", Vector2(64, 48))
		minus.pressed.connect(func() -> void:
			task_changed.emit(t, -1, _task_base, _task_species)
			_refresh_task_counts())
		row.add_child(minus)
		var count := Label.new()
		count.text = str(_colony.task_count(t, base, _task_species))
		count.custom_minimum_size = Vector2(44, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(count)
		_task_counts[t] = count
		var plus := _button("+", Vector2(64, 48))
		plus.pressed.connect(func() -> void:
			task_changed.emit(t, 1, _task_base, _task_species)
			_refresh_task_counts())
		row.add_child(plus)
		if all and bases.size() > 1 and _colony.task_count(t) > 0:
			var parts := []
			for b in bases:
				var n := _colony.task_count(t, b)
				if n > 0:
					parts.append("%s %d" % [_colony.base_name(b), n])
			var where := Label.new()
			where.text = ", ".join(parts)
			where.add_theme_font_size_override("font_size", 13)
			where.add_theme_color_override("font_color", Color("9a9a9a"))
			where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(where)
	if shown == 0:
		_note(box, "Aquí no hay nadie de ese tipo.", Color("e6cf3f"))
	var whistle := _button("Silbar: que te sigan los adultos", Vector2(0, 48))
	whistle.pressed.connect(func() -> void:
		_popup.visible = false
		whistle_pressed.emit())
	box.add_child(whistle)
	_section(box, "Censo")
	_note(box, _colony.census_text())
	_close_row(box)
	_popup_scroll.set_deferred("scroll_vertical", keep)


func _build_census(root: Control) -> void:
	_census = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.08, 0.96)
	bg.set_content_margin_all(14)
	bg.set_corner_radius_all(4)
	_census.add_theme_stylebox_override("panel", bg)
	root.add_child(_census)
	var vb := VBoxContainer.new()
	_census.add_child(vb)
	_census_label = Label.new()
	vb.add_child(_census_label)
	var close := _button("Cerrar", Vector2(0, 44))
	close.pressed.connect(func() -> void: _census.visible = false)
	vb.add_child(close)
	_census.position = Vector2(290, 90)
	_census.visible = false


func _build_popup(root: Control) -> void:
	# A dark backdrop over the whole screen: tapping outside the window closes it.
	_popup = ColorRect.new()
	_popup.color = Color(0, 0, 0, 0.45)
	_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if keep_on_release:
				# The finger that opened it with a long press is lifting.
				keep_on_release = false
			elif not _popup_panel.get_global_rect().has_point(e.position):
				_popup.visible = false)
	root.add_child(_popup)
	_popup_panel = PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.03, 0.02, 0.98)
	bg.border_color = Color(0.35, 0.3, 0.2)
	bg.set_border_width_all(2)
	bg.set_content_margin_all(12)
	bg.set_corner_radius_all(6)
	_popup_panel.add_theme_stylebox_override("panel", bg)
	_popup.add_child(_popup_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_popup_panel.add_child(vb)
	# Header: title and a big close button, always visible.
	var head := HBoxContainer.new()
	vb.add_child(head)
	_popup_title = Label.new()
	_popup_title.add_theme_font_size_override("font_size", 22)
	_popup_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_popup_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(_popup_title)
	var x := _button("✕", Vector2(64, 56))
	x.add_theme_font_size_override("font_size", 26)
	x.pressed.connect(func() -> void: _popup.visible = false)
	head.add_child(x)
	_popup_scroll = ScrollContainer.new()
	_popup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_popup_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_popup_scroll.get_v_scroll_bar().custom_minimum_size.x = 16
	vb.add_child(_popup_scroll)
	_popup_box = VBoxContainer.new()
	_popup_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_popup_box.add_theme_constant_override("separation", 8)
	_popup_scroll.add_child(_popup_box)
	_popup_more = Label.new()
	_popup_more.text = "▼ desliza para ver más ▼"
	_popup_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_more.add_theme_color_override("font_color", Color("e6cf3f"))
	_popup_more.add_theme_font_size_override("font_size", 15)
	vb.add_child(_popup_more)
	var ds := DragScroll.new()
	ds.scroll = _popup_scroll
	add_child(ds)
	_popup.visible = false


func _process(_delta: float) -> void:
	_expire_messages()
	if _popup != null and _popup.visible:
		var bar := _popup_scroll.get_v_scroll_bar()
		_popup_more.modulate.a = 1.0 if bar.max_value - bar.page > _popup_scroll.scroll_vertical + 4 else 0.0


## Opens the shared popup with a title; returns the box to fill.
func _open_popup(title: String) -> VBoxContainer:
	for c in _popup_box.get_children():
		_popup_box.remove_child(c)
		c.queue_free()
	_popup_title.text = title
	_popup.visible = true
	var vp := get_viewport().get_visible_rect().size
	var w := minf(680.0, vp.x - 32.0)
	var h := vp.y - 32.0
	_popup_panel.position = Vector2((vp.x - w) / 2.0, 16.0)
	_popup_panel.size = Vector2(w, h)
	_popup_panel.custom_minimum_size = Vector2(w, h)
	_popup_scroll.scroll_vertical = 0
	return _popup_box


func _close_row(box: VBoxContainer) -> void:
	var close := _button("Cerrar", Vector2(0, 48))
	close.pressed.connect(func() -> void: _popup.visible = false)
	box.add_child(close)


func _note(box: VBoxContainer, text: String, color := Color("c9c9c9")) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", color)
	box.add_child(l)


func _section(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_color_override("font_color", Color("e6cf3f"))
	box.add_child(l)


func _open_build() -> void:
	var box := _open_popup("Construir")
	_section(box, "Campamento")
	for spec in [
		[TileTypes.Obj.FIRE, "Fogata", "Visión de noche; descansas mejor; para la cerámica."],
		[TileTypes.Obj.SHELTER, "Refugio", "Descansas mucho mejor. Tus monos dejan aquí lo que recolectan."],
		[TileTypes.Obj.TRAP, "Trampa", "Cebo de 2 frutas (monos) o de miel (Robustos); aléjate y espera."],
		[TileTypes.Obj.CORRAL, "Corral", "Cebo de 3 frutas: atrapa jabalíes. En 2 días se acostumbran y los domas."],
		[TileTypes.Obj.CAGE, "Jaula-trampa", "Cebo de 3 de carne: de noche atrapa un jaguar adulto. Llévalo a tu complejo de bestias para que críe."],
		[TileTypes.Obj.TOTEM, "Tótem de tu rostro", "Tus cautivos se doman más rápido y tus monos aguantan un día más de hambre."],
		[TileTypes.Obj.KILN, "Carbonera", "Junto a ella: madera → carbón vegetal."],
		[TileTypes.Obj.FURNACE, "Horno de fundición", "Junto a él: mineral + carbón → cobre, estaño, bronce."],
		[TileTypes.Obj.BOAT_RAFT, "Balsa", "Se construye en el agua, junto a la orilla. Lenta pero te lleva por el río."],
		[TileTypes.Obj.BOAT_CANOE, "Canoa", "Como la balsa, pero más del doble de rápida."],
		[TileTypes.Obj.WATERWHEEL, "Rueda hidráulica", "En el río: los hornos cercanos funden el doble de rápido. Sin ella no hay hierro ni acero."],
		[TileTypes.Obj.STEAM_ENGINE, "Máquina de vapor", "Donde quieras: da fuerza a los hornos como la rueda hidráulica, y fabricar junto a ella es el doble de rápido."],
		[TileTypes.Obj.BOAT_SAIL, "Velero", "En el agua, junto a la orilla. Con brújula cruza el mar abierto hasta las Mil Islas."],
		[TileTypes.Obj.BOAT_STEAM, "Barco de vapor", "Como el velero pero mucho más rápido: no depende del viento."],
		[TileTypes.Obj.CANNON, "Cañón", "Dispara solo a los guerreros que se acerquen a 10 casillas (usa tu pólvora)."],
		[TileTypes.Obj.WATCHTOWER, "Torre de vigilancia", "Ve 20 casillas a la redonda siempre (más con catalejo), sus arqueros flechan a los guerreros que se acercan y marca tus tierras: tu gente recolecta hasta 25 casillas de cada torre y lo que junta ahí entra directo a tu inventario. Con el Reino → Torres en automático, tus aldeas y bases levantan las suyas."],
	]:
		var kind: int = spec[0]
		var b := _button("%s  (%s)" % [spec[1], Items.cost_text(Player.BUILD_COST[kind])], Vector2(0, 52))
		var lacking := {}
		for item in Player.BUILD_COST[kind].keys():
			if _player != null and _player.inv.get(item, 0) < Player.BUILD_COST[kind][item]:
				lacking[item] = Player.BUILD_COST[kind][item]
		var need: String = Player.BUILD_TECH.get(kind, "")
		if need != "" and not _research.has(need):
			b.disabled = true
			b.text += "  · investiga %s" % _research.tech_name(need)
		b.pressed.connect(func() -> void:
			_popup.visible = false
			build_pressed.emit(kind))
		box.add_child(b)
		if _colony != null and kind != TileTypes.Obj.CAGE and kind != TileTypes.Obj.TRAP and kind != TileTypes.Obj.CORRAL:
			# Leave it as a plan: your builders put it up with your material.
			var pb := _button("📐 Dejar plano (lo hacen tus constructores)", Vector2(0, 44))
			pb.disabled = b.disabled
			pb.pressed.connect(func() -> void:
				_popup.visible = false
				build_plan_pressed.emit(kind))
			box.add_child(pb)
		if not lacking.is_empty():
			_rich(box, "Te falta: " + _needs_bbcode(lacking), 15)
		_note(box, spec[2])

	_section(box, "Defensa (por tramos: toca dónde empieza y dónde termina)")
	var can_wall := _research.has("palisade")
	if not can_wall:
		_note(box, "Investiga Foso y empalizada para construir muros, puertas y fosos.", Color("e6cf3f"))
	for spec in [
		[TileTypes.Obj.PALISADE, "Empalizada", "2 madera por casilla. Detiene a los animales."],
		[TileTypes.Obj.STONE_WALL, "Muro de piedra seca", "3 piedra por casilla. Más duro."],
		[TileTypes.Obj.GATE, "Puerta", "4 madera. Cerrada: se abre sola para ti, tus monos, tus animales y tu gente; los salvajes y los enemigos no pasan. Tócala para dejarla abierta para todos."],
		[World.PLAN_MOAT, "Foso", "Se cava; si toca el río o una charca, se llena de agua."],
		[World.PLAN_PLANT, "Sembrar", "1 semilla por casilla: un arbusto de fruta en 3 días. Siembra en hileras."],
		[World.PLAN_ROAD, "Camino", "1 piedra por casilla: todos caminan mucho más rápido por él."],
		[World.PLAN_TREE, "Reforestar", "Gratis: plantas un arbolito por casilla; en 5 días es un árbol. (Los tocones también rebrotan solos en 8 días.)"],
		[World.PLAN_CLEAR, "Desmontar", "Toca dos esquinas: talan y arrancan árboles, lianas y arbustos (te quedas con la madera, la fibra y la fruta). Los tocones arrancados no rebrotan."],
		[TileTypes.Obj.MORTAR_WALL, "Muralla con mortero", "3 piedra + 1 cal por casilla: no se quema, la más dura."],
	]:
		var kind: int = spec[0]
		var b := _button(spec[1], Vector2(0, 52))
		b.disabled = not can_wall and kind != World.PLAN_TREE and kind != World.PLAN_CLEAR
		if kind == World.PLAN_PLANT:
			b.disabled = not _research.has("agriculture")
			if b.disabled:
				b.text += "  · investiga Agricultura"
		elif kind == World.PLAN_ROAD:
			b.disabled = not _research.has("roads")
			if b.disabled:
				b.text += "  · investiga Caminos"
		elif kind == TileTypes.Obj.MORTAR_WALL:
			b.disabled = not _research.has("lime")
			if b.disabled:
				b.text += "  · investiga Cal y mortero"
		b.pressed.connect(func() -> void:
			_popup.visible = false
			plan_pressed.emit(kind))
		box.add_child(b)
		_note(box, spec[2])
	if not _world.plans.is_empty():
		_section(box, "Planos pendientes: %d casillas" % _world.plans.size())
		var go := _button("Seguir construyendo", Vector2(0, 52))
		go.pressed.connect(func() -> void:
			_popup.visible = false
			resume_plans_pressed.emit())
		box.add_child(go)
		var drop := _button("Cancelar planos", Vector2(0, 48))
		drop.pressed.connect(func() -> void:
			_popup.visible = false
			cancel_plans_pressed.emit())
		box.add_child(drop)

	_section(box, "Complejos")
	var mark := _button("Marcar complejo (toca dos esquinas)", Vector2(0, 52))
	mark.pressed.connect(func() -> void:
		_popup.visible = false
		complex_pressed.emit())
	box.add_child(mark)
	_note(box, "Zonas con nombre (Alfa, Beta...), cada tipo con su bono. Toca uno para ver quién vive ahí, cambiarlo, agrandarlo o cercarlo (también tocando su nombre en el mapa).")
	for c in _complexes.list:
		var cname: String = c["name"]
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = Complexes.describe(c)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var see := _button("Ver", Vector2(90, 44))
		see.pressed.connect(func() -> void:
			_popup.visible = false
			complex_opened.emit(cname))
		row.add_child(see)
		box.add_child(row)
	_close_row(box)


var _map_zoom := 1.0


func show_map(tex: Texture2D, regions: Array[String], focus := Vector2i(-1, -1)) -> void:
	var box := _open_popup("Mapa del mundo")
	var vp := get_viewport().get_visible_rect().size
	var view_w := minf(680.0, vp.x - 32.0) - 24.0
	var view_h := maxf(220.0, vp.y - 250.0)
	# A window onto the map: zoom with − / +, drag to look around.
	var clip := Control.new()
	clip.clip_contents = true
	clip.custom_minimum_size = Vector2(view_w, view_h)
	clip.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("0b0e14")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(bg)
	var img := TextureRect.new()
	img.texture = tex
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(img)
	box.add_child(clip)
	var tsize := Vector2(tex.get_width(), tex.get_height())
	var fit := minf(view_w / tsize.x, view_h / tsize.y)
	var apply := func(center: Vector2) -> void:
		var s := fit * _map_zoom
		img.size = tsize * s
		img.position = Vector2(view_w, view_h) / 2.0 - center * s
	var center := Vector2(focus) if focus.x >= 0 and _map_zoom > 1.0 else tsize / 2.0
	apply.call(center)
	var last := [Vector2(-1e9, -1e9)]
	clip.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
			var mm := e as InputEventMouseMotion
			# A finger drag can arrive twice in the browser: move once.
			if mm.position != last[0] or mm.relative == Vector2.ZERO:
				img.position += mm.relative
			last[0] = mm.position
			clip.accept_event())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var current_center := func() -> Vector2:
		return (Vector2(view_w, view_h) / 2.0 - img.position) / (fit * _map_zoom)
	var minus := _button("−", Vector2(80, 48))
	minus.pressed.connect(func() -> void:
		var c: Vector2 = current_center.call()
		_map_zoom = maxf(1.0, _map_zoom / 2.0)
		apply.call(c if _map_zoom > 1.0 else tsize / 2.0))
	row.add_child(minus)
	var plus := _button("+", Vector2(80, 48))
	plus.pressed.connect(func() -> void:
		var c: Vector2 = current_center.call()
		_map_zoom = minf(16.0, _map_zoom * 2.0)
		apply.call(c))
	row.add_child(plus)
	var me := _button("Centrar en mí", Vector2(0, 48))
	me.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	me.pressed.connect(func() -> void:
		if _map_zoom <= 1.0:
			_map_zoom = 4.0
		apply.call(Vector2(focus)))
	row.add_child(me)
	_note(box, "Rojo: tú · amarillo: tus bases · naranja: tus aldeas · blanco: otras aldeas · gris oscuro: sin explorar (el marco es el borde del mundo). Has recorrido: " + ", ".join(regions) + ".")
	_close_row(box)


## A popup with notes and a list of [label, Callable, disabled] choices.
func open_choices(title: String, notes: Array, choices: Array) -> void:
	var box := _open_popup(title)
	for n in notes:
		_note(box, n)
	for c in choices:
		var b := _button(c[0], Vector2(0, 52))
		b.disabled = c.size() > 2 and c[2]
		var cb: Callable = c[1]
		b.pressed.connect(func() -> void:
			_popup.visible = false
			cb.call())
		box.add_child(b)
	_close_row(box)


## Yes/no question; calls on_yes if accepted.
func confirm(question: String, yes_text: String, on_yes: Callable) -> void:
	var box := _open_popup(question)
	var yes := _button(yes_text, Vector2(0, 52))
	yes.pressed.connect(func() -> void:
		_popup.visible = false
		on_yes.call())
	box.add_child(yes)
	_close_row(box)


func choose_complex_type(size: Vector2i) -> void:
	var box := _open_popup("¿Qué es este complejo? (%d×%d)" % [size.x, size.y])
	for type in Complexes.TYPES.keys():
		var b := _button(Complexes.TYPES[type]["name"], Vector2(0, 48))
		b.pressed.connect(func() -> void:
			_popup.visible = false
			complex_type_chosen.emit(type))
		box.add_child(b)
		_note(box, Complexes.TYPES[type]["info"])
	_close_row(box)


const OK_COLOR := "#8fd16a"
const MISSING_COLOR := "#ff5a4a"


## "3 fibra (tienes 16)" in green, or "3 fibra (tienes 1, faltan 2)" in red.
func _needs_bbcode(needs: Dictionary) -> String:
	var parts := []
	for id in needs.keys():
		var n: int = int(needs[id])
		if n <= 0:
			continue
		var have: int = _player.inv.get(id, 0) if _player != null else 0
		if have >= n:
			parts.append("[color=%s]%d %s (tienes %d)[/color]" % [OK_COLOR, n, Items.label(id).to_lower(), have])
		else:
			parts.append("[color=%s]%d %s (tienes %d, faltan %d)[/color]" % [MISSING_COLOR, n, Items.label(id).to_lower(), have, n - have])
	return ", ".join(parts)


func _rich(box: VBoxContainer, bb: String, size := 16) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_font_size_override("bold_font_size", size + 1)
	l.text = bb
	box.add_child(l)


## Where a recipe has to be made, in red if you're not there.
func _station_bbcode(r: Dictionary) -> String:
	var near: String = r.get("near", "fire" if r["near_fire"] else "")
	var parts := []
	if near != "":
		var ok := _player != null and _world.near(_player.cell, Player.NEAR[near], 2)
		parts.append("[color=%s]junto a %s%s[/color]" % [OK_COLOR if ok else MISSING_COLOR, Player.NEAR_NAME[near],
			"" if ok else " (no estás junto a una)"])
	if r.get("water_power", false):
		var okw := _player != null and _world.powered(_player.cell, Player.WATER_POWER_RANGE)
		parts.append("[color=%s]con una rueda hidráulica cerca%s[/color]" % [OK_COLOR if okw else MISSING_COLOR, "" if okw else " (no hay)"])
	return " · ".join(parts)


func _open_craft() -> void:
	var box := _open_popup("Fabricar")
	var book := _button("📖 Recetario: todo lo que se puede fabricar", Vector2(0, 48))
	book.pressed.connect(_open_recipe_book)
	box.add_child(book)
	if _colony != null and _colony.task_count("craft") > 0:
		var parts := []
		for o in _colony.craft_orders:
			if o.has("keep"):
				continue
			else:
				parts.append("%d %s" % [o["left"], _research.recipes[o["recipe"]]["name"].to_lower()])
		_note(box, "Tienes %d artesanos: hacen lo que les encargues (sin encargos no hacen nada). 'Mantener' es para siempre: fabrican hasta la meta (500 de base; 'Meta ↑' la sube) y vuelven cuando gastas. En Trabajos puedes poner a cada quien a fabricar una sola cosa. Encargos: %s. Usan tu material y necesitan la fogata, carbonera u horno cerca de su base." % [
			_colony.task_count("craft"), ", ".join(parts) if not parts.is_empty() else "ninguno"], Color("e6cf3f"))
		var auto := _button("Automático: todo lo que aprendes se mantiene en %d (%s)" % [Colony.KEEP_STOCK, "prendido" if _colony.auto_keep else "apagado"], Vector2(0, 44))
		auto.pressed.connect(func() -> void:
			_colony.auto_keep = not _colony.auto_keep
			if not _colony.auto_keep:
				_colony.craft_orders = _colony.craft_orders.filter(func(o: Dictionary) -> bool: return not o.has("keep"))
			else:
				_colony.sync_keep()
			_open_craft())
		box.add_child(auto)
		for line in _colony.artisans_lines():
			_note(box, "• " + line)
		if _colony.craft_orders.any(func(o: Dictionary) -> bool: return not o.has("keep")):
			var clear := _button("Cancelar encargos (los de una vez)", Vector2(0, 44))
			clear.pressed.connect(func() -> void:
				_colony.craft_orders = _colony.craft_orders.filter(func(o: Dictionary) -> bool: return o.has("keep"))
				_open_craft())
			box.add_child(clear)
	var recipes := _research.available_recipes()
	if recipes.is_empty():
		_note(box, "Todavía no sabes fabricar nada. Investiga para aprender (cuerda, vasijas, ungüento...).")
	# What you can make right now first.
	recipes.sort_custom(func(a: String, b: String) -> bool: return _player.craftable(a) > 0 and _player.craftable(b) == 0)
	for id in recipes:
		var r: Dictionary = _research.recipes[id]
		var can: int = _player.craftable(id) if _player != null else 0
		var station := _station_bbcode(r)
		_rich(box, "[b]%s[/b] → %s · %d min%s\nNecesita: %s%s" % [r["name"], Items.cost_text(r["gives"]), int(r["minutes"]),
			" · puedes hacer %d" % can if can > 0 else "", _needs_bbcode(r["needs"]), "\n" + station if station != "" else ""])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)
		var amounts := [1, 5]
		if can > 5:
			amounts.append(can)
		if _colony != null and _colony.task_count("craft") > 0:
			# Orders for your artisans on their own row (fits a phone).
			var orow := HBoxContainer.new()
			orow.add_theme_constant_override("separation", 6)
			box.add_child(orow)
			var order := _button("Encargar ×5", Vector2(150, 48))
			order.pressed.connect(func() -> void:
				craft_ordered.emit(id, 5)
				_open_craft())
			orow.add_child(order)
			var keep_on: bool = _colony.keeps(id)
			var keep := _button("Quitar 'siempre'" if keep_on else "Mantener %d" % _colony.target_of(id), Vector2(170, 48))
			keep.pressed.connect(func() -> void:
				_colony.toggle_keep(id)
				_open_craft())
			orow.add_child(keep)
			var meta := _button("Meta %d ↑" % _colony.target_of(id), Vector2(130, 48))
			meta.pressed.connect(func() -> void:
				_colony.raise_target(id)
				_open_craft())
			orow.add_child(meta)
		for n in amounts:
			var label := "Todo (%d)" % n if n > 5 else "×%d" % n
			var b := _button(label, Vector2(110, 48))
			b.disabled = can < n or n <= 0 or station.contains(MISSING_COLOR)
			var count: int = n
			b.pressed.connect(func() -> void:
				_popup.visible = false
				craft_pressed.emit(id, count))
			row.add_child(b)
	_close_row(box)


## Every recipe in the game: what it needs, what it gives, where, and the
## technology that teaches it if you don't know it yet.
func _open_recipe_book() -> void:
	var box := _open_popup("Recetario")
	var back := _button("← Volver a Fabricar", Vector2(0, 48))
	back.pressed.connect(_open_craft)
	box.add_child(back)
	var known := []
	var unknown := []
	for id in _research.recipes.keys():
		if _research.has(_research.recipes[id]["requires"]):
			known.append(id)
		else:
			unknown.append(id)
	_section(box, "Sabes hacer (%d)" % known.size())
	for id in known:
		var r: Dictionary = _research.recipes[id]
		var station := _station_bbcode(r)
		_rich(box, "[b]%s[/b] → %s · %d min\n%s%s" % [r["name"], Items.cost_text(r["gives"]), int(r["minutes"]),
			_needs_bbcode(r["needs"]), "\n" + station if station != "" else ""])
	_section(box, "Por aprender (%d)" % unknown.size())
	for id in unknown:
		var r: Dictionary = _research.recipes[id]
		var tech: String = r["requires"]
		var how := "investiga [b]%s[/b]" % _research.tech_name(tech)
		if not _research.ideas().has(tech):
			how += " (todavía no se te ocurre: explora y descubre materiales)"
		_rich(box, "[color=#9a9a9a][b]%s[/b] → %s · %s\nNecesitará: %s[/color]" % [r["name"], Items.cost_text(r["gives"]), how,
			Items.cost_text(r["needs"])])
	_close_row(box)


func _open_research() -> void:
	var box := _open_popup("Investigar")
	_note(box, "Lo que ves y lo que juntas te da ideas. Investigar cuesta materiales (una vez) y horas de una mente: la tuya o la de tus sabios. Si te interrumpes, no pierdes lo avanzado.")
	if _research.current != "" or not _research.queue.is_empty():
		_section(box, "En curso y en cola")
		if _research.current != "":
			_note(box, "Ahora: %s (%d%%)" % [_research.tech_name(_research.current), int(_research.fraction(_research.current) * 100)], Color("8fd16a"))
		for k in _research.queue.size():
			var qt: String = _research.queue[k]
			var row := HBoxContainer.new()
			box.add_child(row)
			var l := Label.new()
			l.text = "%d. %s" % [k + 1, _research.tech_name(qt)]
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var rm := _button("Quitar", Vector2(96, 44))
			rm.pressed.connect(func() -> void:
				_research.dequeue(qt)
				_open_research())
			row.add_child(rm)
		_note(box, "Cuando acaba una, sigue sola la siguiente (con tus sabios, o contigo si estás pensando). Lo pagado no se pierde.")
	var ideas := _research.ideas()
	if ideas.is_empty():
		_note(box, "No tienes ideas nuevas. Explora: pedernal en las orillas del río, arcilla en el lodo, lianas y hierbas cerca de los árboles.", Color("e6cf3f"))
	else:
		_section(box, "Ideas")
	for id in ideas:
		var t: Dictionary = _research.techs[id]
		var pct := int(_research.fraction(id) * 100)
		var paid := _research.paid.has(id)
		var bb := "[b]%s[/b] · %d h%s\n%s\n[color=#bdbdbd]%s[/color]" % [t["name"], int(t["hours"]), "  · %d%%" % pct if pct > 0 else "",
			"[color=%s]ya pagado[/color]" % OK_COLOR if paid else "Cuesta: " + _needs_bbcode(t["cost"]), t["effect"]]
		_rich(box, bb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var go := _button("Investigar ahora", Vector2(190, 48))
		go.pressed.connect(func() -> void:
			_popup.visible = false
			research_pressed.emit(id))
		row.add_child(go)
		var queued: bool = id in _research.queue or id == _research.current
		var q := _button("En cola" if queued else "A la cola", Vector2(150, 48))
		q.disabled = queued
		q.pressed.connect(func() -> void:
			research_queued.emit(id)
			_open_research())
		row.add_child(q)
	var known: Array[String] = []
	for id in _research.known.keys():
		known.append(_research.tech_name(id))
	if not known.is_empty():
		_note(box, "Ya sabes: " + ", ".join(known), Color("8fd16a"))
	var hidden := _research.undiscovered_count()
	if hidden > 0:
		_note(box, "Hay %d ideas más por descubrir." % hidden)
	_close_row(box)


func _open_menu() -> void:
	var box := _open_popup("Menú")
	var save := _button("Guardar ahora", Vector2(0, 52))
	save.pressed.connect(func() -> void:
		_popup.visible = false
		save_pressed.emit())
	box.add_child(save)
	var send := _button("Mandar mi partida (para revisar un problema)", Vector2(0, 52))
	send.pressed.connect(func() -> void:
		_popup.visible = false
		send_save_pressed.emit())
	# The web build has no telemetry: nowhere to send the game to.
	if not OS.has_feature("web"):
		box.add_child(send)
	else:
		send.queue_free()
	var fresh := _button("Nueva partida", Vector2(0, 52))
	fresh.pressed.connect(func() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		if now - _new_game_armed < 4.0:
			new_game_pressed.emit()
		else:
			_new_game_armed = now
			fresh.text = "¿Seguro? Toca otra vez: se borra tu partida")
	box.add_child(fresh)
	var log_b := _button("Bitácora (todo lo que ha pasado)", Vector2(0, 52))
	log_b.pressed.connect(open_history)
	box.add_child(log_b)
	var ars := _button("Arsenal (armas y tu ejército)", Vector2(0, 52))
	ars.pressed.connect(func() -> void: arsenal_pressed.emit())
	box.add_child(ars)
	var pl := _button("Plagas y enfermedades", Vector2(0, 52))
	pl.pressed.connect(func() -> void: plagues_pressed.emit())
	box.add_child(pl)
	var cr := _button("Créditos y licencias", Vector2(0, 52))
	cr.pressed.connect(open_credits)
	box.add_child(cr)
	if OS.has_feature("web"):
		_note(box, "La partida se guarda sola cada minuto en este navegador (no en otro equipo ni en modo incógnito).")
	else:
		_note(box, "La partida se guarda sola cada minuto y al salir.")
	_close_row(box)


## Who made the art and the engine (the same text as CREDITOS.md).
func open_credits() -> void:
	var box := _open_popup("Créditos")
	_section(box, "KINGDOM")
	_note(box, "Diseño, programación y piezas de arte propias: Producciones Chafas (produccioneschafas.com).")
	_section(box, "Arte (CC0, dominio público)")
	_note(box, "Tiny Town, Tiny Dungeon, Tiny Farm y Tiny Battle: Kenney (kenney.nl).")
	_note(box, "Tiny Creatures: Clint Bellanger (clintbellanger.net), expansión de los packs de Kenney.")
	_note(box, "Las piezas que faltaban se dibujaron en el mismo estilo (16×16, misma paleta).")
	_section(box, "Motor")
	_note(box, "Hecho con Godot Engine (godotengine.org), licencia MIT. © 2014-present Godot Engine contributors; © 2007-2014 Juan Linietsky, Ariel Manzur. Licencias de terceros del motor: godotengine.org/license")
	_section(box, "Letras")
	_note(box, "Open Sans (la de Godot), SIL Open Font License 1.1. Símbolos: subconjunto de DejaVu Sans (licencia Bitstream Vera; renombrado Kingdom Symbols). Emoji: subconjunto de Noto Color Emoji (Google, SIL Open Font License 1.1).")
	_close_row(box)


func _build_game_over(root: Control) -> void:
	_game_over = PanelContainer.new()
	root.add_child(_game_over)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_game_over.add_child(vb)
	_game_over_label = Label.new()
	_game_over_label.add_theme_font_size_override("font_size", 28)
	_game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_game_over_label.custom_minimum_size = Vector2(600, 0)
	vb.add_child(_game_over_label)
	var again := _button("Volver a empezar", Vector2(220, 56))
	again.pressed.connect(func() -> void: restart_pressed.emit())
	vb.add_child(again)
	_game_over.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_game_over.grow_vertical = Control.GROW_DIRECTION_BOTH
	_game_over.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_game_over.visible = false


# --- updates --------------------------------------------------------------

## Shown while warriors attack near you: attacks the closest one.
func set_recall_visible(on: bool) -> void:
	if _recall_btn != null and _recall_btn.visible != on:
		_recall_btn.visible = on


func set_dismount_visible(on: bool) -> void:
	if _dismount_btn != null and _dismount_btn.visible != on:
		_dismount_btn.visible = on


func set_fight_visible(on: bool) -> void:
	if _fight_btn != null:
		_fight_btn.visible = on


func update_stats(p: Player) -> void:
	_bars["health"].value = p.health
	_bars["food"].value = p.hunger
	_bars["water"].value = p.thirst
	_bars["energy"].value = p.energy
	_refresh_inventory(p)
	_layout_top()
	_status_label.text = p.status_text()


func update_monkeys(colony: Colony) -> void:
	_colony = colony
	var tamed := colony.tamed_monkeys().size()
	var any := tamed > 0
	for m in colony.monkeys:
		if m.state == Monkey.State.CAPTIVE:
			any = true
	_monkey_box.visible = any
	if not any:
		return
	var robust := 0
	var people := 0
	for m in colony.tamed_monkeys():
		if m.is_robust():
			robust += 1
		elif m.is_human():
			people += 1
	_monkey_label.text = "Gente %d · Robustos %d · Monos %d" % [people, robust, tamed - robust - people]
	for task in _task_labels.keys():
		_task_labels[task].text = str(colony.task_count(task))
	if _census.visible:
		_census_label.text = colony.census_text()
	# The open jobs window follows changes made elsewhere (complex menus, helpers).
	if _popup.visible and _popup_title.text.begins_with("Trabajos"):
		_refresh_task_counts()


func toggle_census() -> void:
	_census.visible = not _census.visible


func update_clock(text: String) -> void:
	var parts := text.split(" ", false)
	if parts.size() >= 3:
		_clock_day = int(parts[1])
		_clock_hm = parts[2]
	_clock_label.text = text + "\n" + _build_text


func set_speed(speed: int) -> void:
	_speed_buttons[speed].button_pressed = true


func add_message(text: String) -> void:
	history.append({"d": _clock_day, "h": _clock_hm, "t": text})
	if history.size() > MAX_HISTORY:
		history = history.slice(history.size() - MAX_HISTORY)
	_messages.append(text)
	_message_times.append(Time.get_ticks_msec() / 1000.0)
	while _messages.size() > MAX_MESSAGES:
		_messages.pop_front()
		_message_times.pop_front()
	_show_log()


static func is_alert(text: String) -> bool:
	for w in ALERT_WORDS:
		if text.contains(w):
			return true
	return false


## The log: every message, newest first, grouped by day. Warnings in red.
func open_history() -> void:
	var box := _open_popup("Bitácora")
	if history.is_empty():
		_note(box, "Todavía no ha pasado nada.")
	_note(box, "Lo más nuevo arriba. En rojo, peligros y amenazas. Toca los avisos de la pantalla para abrirla.", Color("9a9a9a"))
	var day := -1
	for i in range(history.size() - 1, -1, -1):
		var e: Dictionary = history[i]
		if int(e.get("d", 0)) != day:
			day = int(e.get("d", 0))
			_section(box, "Día %d" % day)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var h := Label.new()
		h.text = str(e.get("h", ""))
		h.custom_minimum_size = Vector2(56, 0)
		h.add_theme_font_size_override("font_size", 15)
		h.add_theme_color_override("font_color", Color("8a8a8a"))
		row.add_child(h)
		var l := Label.new()
		var text := str(e.get("t", ""))
		l.text = text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color("ff7a6e") if is_alert(text) else Color("d8d8d8"))
		row.add_child(l)
	_close_row(box)


func _show_log() -> void:
	_log.text = "\n".join(_messages)
	_log.visible = not _messages.is_empty()


func _expire_messages() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	while not _message_times.is_empty() and now - _message_times[0] > MESSAGE_SECONDS:
		_messages.pop_front()
		_message_times.pop_front()
		changed = true
	if changed:
		_show_log()


func show_build_hint(text: String) -> void:
	_hint.text = text
	_hint_box.visible = true


func hide_build_hint() -> void:
	_hint_box.visible = false


func show_game_over(text: String) -> void:
	_game_over_label.text = text
	_game_over.visible = true


# --- helpers --------------------------------------------------------------

func _button(text: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	return b


func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
