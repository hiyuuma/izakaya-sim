extends Node2D

const Layout = preload("res://data/layout.gd")
const Simulation = preload("res://scripts/simulation.gd")
const ORIGIN := Vector2(470, 180)
const STATUS := ["入口待ち", "案内中", "注文待ち", "料理待ち", "飲食中", "会計待ち", "退店中"]
const CUSTOMER_COLORS := [Color("#7489ab"), Color("#c39157"), Color("#bd7494")]
const FURNITURE_COLORS := {
	"counter": Color("#a26344"), "table": Color("#ae7452"), "chair": Color("#805540"),
	"grill": Color("#a65146"), "drinks": Color("#658077"), "register": Color("#877998"),
}

var simulation := Simulation.new()
var speed := 1
var paused := false
var accumulator := 0.0
var hud: Label
var summary: Label
var pause_button: Button

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#221d23"))
	var interface := CanvasLayer.new()
	add_child(interface)
	hud = Label.new()
	hud.position = Vector2(32, 22)
	hud.add_theme_font_size_override("font_size", 22)
	interface.add_child(hud)
	summary = Label.new()
	summary.position = Vector2(32, 556)
	summary.add_theme_font_size_override("font_size", 18)
	interface.add_child(summary)
	var controls := HBoxContainer.new()
	controls.position = Vector2(756, 570)
	controls.add_theme_constant_override("separation", 8)
	interface.add_child(controls)
	pause_button = Button.new()
	pause_button.text = "ポーズ"
	pause_button.pressed.connect(_toggle_pause)
	controls.add_child(pause_button)
	var group := ButtonGroup.new()
	for factor in [1, 4, 16]:
		var button := Button.new()
		button.text = "×%d" % factor
		button.custom_minimum_size.x = 62
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = factor == speed
		button.pressed.connect(_set_speed.bind(factor))
		controls.add_child(button)
	_refresh()

func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "再開" if paused else "ポーズ"

func _set_speed(factor: int) -> void:
	speed = factor

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_toggle_pause()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if paused or simulation.finished:
		return
	accumulator += minf(delta, 0.25) * speed * 1.4
	while accumulator >= Simulation.STEP and not simulation.finished:
		simulation.step()
		accumulator -= Simulation.STEP
	_refresh()

func _refresh() -> void:
	var clock := mini(int(simulation.minute), Simulation.CLOSE)
	hud.text = "%02d:%02d     資金 ¥%d     本日売上 ¥%d     店内 %d人     平均満足度 %.1f" % [
		clock / 60, clock % 60, simulation.funds(), simulation.revenue,
		simulation.headcount(), simulation.average_satisfaction()]
	if simulation.finished:
		summary.text = "営業終了   売上 ¥%d   来店 %d人（会計 %d人）   平均満足度 %.1f\n食材原価 ¥%d" % [
			simulation.revenue, simulation.arrived, simulation.paid_guests,
			simulation.average_satisfaction(), simulation.ingredient_cost]
		pause_button.disabled = true
	elif simulation.minute >= Simulation.CLEAR_TABLES:
		summary.text = "閉店準備中"
	queue_redraw()

func _point(cell: Vector2) -> Vector2:
	return ORIGIN + Layout.project(cell)

func _diamond(center: Vector2, half_width: float, half_height: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -half_height), center + Vector2(half_width, 0),
		center + Vector2(0, half_height), center + Vector2(-half_width, 0)]), color)

func _block(center: Vector2, width: float, depth: float, height: float, color: Color) -> void:
	var top := center - Vector2(0, height)
	var left := Vector2(-width, 0)
	var front := Vector2(0, depth)
	var right := Vector2(width, 0)
	draw_colored_polygon(PackedVector2Array([top + left, top + front, center + front, center + left]), color.darkened(0.27))
	draw_colored_polygon(PackedVector2Array([top + front, top + right, center + right, center + front]), color.darkened(0.40))
	_diamond(top, width, depth, color)

func _draw() -> void:
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var shade := Color("#654939") if x % 2 == 0 else Color("#705140")
			_diamond(_point(Vector2(x, y)), 32, 16, shade)
			_diamond(_point(Vector2(x, y)), 30.5, 15.25, shade.lightened(0.06))
	for x in Layout.SIZE.x:
		_block(_point(Vector2(x, -1)), 32, 16, 35, Color("#634450"))
	for y in Layout.SIZE.y:
		_block(_point(Vector2(-1, y)), 32, 16, 35, Color("#73505a"))
	for cell in Layout.ENTRY_QUEUE + Layout.PAY_QUEUE:
		_diamond(_point(Vector2(cell)), 9, 4, Color("#95705a"))
	_diamond(_point(Vector2(Layout.ENTRY)), 30, 14, Color("#957044"))
	_diamond(_point(Vector2(Layout.PICKUP)), 27, 12, Color("#7b8e69"))

	var entries: Array[Dictionary] = []
	for object in Layout.furniture():
		entries.append({"point": _point(Vector2(object.cell)), "kind": object.kind})
	for party in simulation.parties:
		if party.state == Simulation.State.DONE:
			continue
		for i in party.members.size():
			var cell: Vector2 = party.members[i].position
			var seated: bool = party.state in [Simulation.State.ORDER, Simulation.State.FOOD, Simulation.State.EAT]
			if seated:
				cell = Vector2(simulation.seats[party.seat_group].seats[i].cell)
			var point := _point(cell)
			if not seated:
				point.x += (i - (party.members.size() - 1) * 0.5) * 7
			entries.append({"point": point, "color": CUSTOMER_COLORS[party.kind],
				"state": party.state if i == 0 else -1, "seated": seated, "role": party.kind})
	for worker in simulation.hall + simulation.kitchen:
		entries.append({"point": _point(worker.body.position),
			"color": Color("#be524e") if worker.station.is_empty() else Color("#4a9b83"),
			"state": -1, "seated": false, "role": 3})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.point.y < b.point.y)
	for item in entries:
		var point: Vector2 = item.point
		if item.has("kind"):
			var low: bool = item.kind == "chair"
			_block(point, 12 if low else 27, 6 if low else 13, 7 if low else 20, FURNITURE_COLORS[item.kind])
		else:
			_draw_person(point, item)
	var font := ThemeDB.fallback_font
	draw_string(font, _point(Vector2(Layout.ENTRY)) + Vector2(-13, 28), "入口", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f3d7a7"))
	draw_string(font, _point(Vector2(Layout.REGISTER)) + Vector2(8, -28), "レジ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f3d7a7"))
	draw_string(font, _point(Vector2(Layout.PICKUP)) + Vector2(-15, 17), "受取口", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#efdec0"))

func _draw_person(point: Vector2, person: Dictionary) -> void:
	point = point.round()
	_diamond(point, 11, 5, Color(0.10, 0.07, 0.08, 0.46))
	var height := 9 if person.seated else 17
	var width := 19 if person.role == Simulation.Kind.GROUP else 16
	draw_rect(Rect2(point + Vector2(-width / 2.0, -height - 2), Vector2(width, height)), person.color)
	draw_rect(Rect2(point + Vector2(-7, -height - 15), Vector2(14, 14)), Color("#eac19f"))
	draw_rect(Rect2(point + Vector2(-8, -height - 17), Vector2(16, 5)), Color("#352831"))
	if person.role == 3:
		draw_rect(Rect2(point + Vector2(-2, -height - 1), Vector2(4, height - 1)), Color("#e4d8bf"))
	if person.state >= 0:
		draw_string(ThemeDB.fallback_font, point + Vector2(-13, -height - 20), STATUS[person.state],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fff1ce"))
