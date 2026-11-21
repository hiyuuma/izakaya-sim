extends Node2D

const Layout = preload("res://data/layout.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Events = preload("res://data/events.gd")
const CAPTURE = preload("res://scripts/capture.gd")
const ORIGIN := Vector2(426, 140)
const PLACEMENT_SCALE := 0.76
const PLACEMENT_OFFSET := Vector2(-24, 55)
const STATUS := ["入口待ち", "案内中", "注文待ち", "料理待ち", "飲食中", "会計待ち", "退店中"]
const CUSTOMER_COLORS := [Color("#7489ab"), Color("#c39157"), Color("#bd7494")]
const FURNITURE_COLORS := {
	"counter": Color("#a26344"), "table": Color("#ae7452"), "chair": Color("#805540"),
	"tatami": Color("#81945c"), "decor": Color("#54836b"),
	"grill": Color("#a65146"), "drinks": Color("#658077"), "register": Color("#877998"),
}

var campaign := Campaign.new()
var on_title := true
var ui: Control
var hud: Label
var status: Label
var japanese_font := SystemFont.new()
var speed := 1
var paused := false
var accumulator := 0.0
var open_tab := "メニュー"
var selected := -2
var valid_cells := {}
var people: Array[Dictionary] = []
var capture_mode := false

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#20191a"))
	japanese_font.font_names = ["Noto Sans CJK JP", "Yu Gothic", "Hiragino Sans", "sans-serif"]
	var theme := Theme.new()
	theme.default_font = japanese_font
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", Color("#f4e5d1"))
	for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#594033")
		if style_name == "hover" or style_name == "pressed":
			style.bg_color = Color("#825941")
		elif style_name == "disabled":
			style.bg_color = Color("#2d2425")
		elif style_name == "focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = Color("#d2a36d")
			style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		theme.set_stylebox(style_name, "Button", style)
	theme.set_color("font_color", "Button", Color("#fff0dc"))
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.theme = theme
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	_render()
	capture_mode = "--capture" in OS.get_cmdline_user_args()
	if capture_mode:
		CAPTURE.run(self)

func _editing() -> bool:
	return not on_title and campaign.state.stage == "management"

func _render() -> void:
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()
	hud = null
	status = null
	if on_title:
		_title()
	else:
		match campaign.state.stage:
			"management": _management()
			"service": _service()
			"settlement": _settlement()
			"complete": _complete()
		if campaign.pending != "":
			for child in ui.find_children("*", "BaseButton", true, false):
				child.focus_mode = Control.FOCUS_NONE
			for child in ui.find_children("*", "LineEdit", true, false):
				child.focus_mode = Control.FOCUS_NONE
			_event_dialog()
	queue_redraw()

func _panel(area: Rect2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = area.position
	panel.size = area.size
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#302527")
	style.border_color = Color("#5c443a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	return box

func _fixed_box(at: Vector2) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = at
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(box)
	return box

func _label(parent: Control, value: String, font_size: int = 16, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable, enabled: bool = true) -> Button:
	var button := Button.new()
	button.text = caption
	button.disabled = not enabled
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _scroll(parent: VBoxContainer, height: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	return rows

func _title() -> void:
	var box := _panel(Rect2(285, 101, 510, 415))
	_label(box, "居酒屋ほろよい堂", 37)
	_label(box, "7営業日で店の評判を星2に上げる", 18)
	_button(box, "新しく始める", func() -> void:
		campaign = Campaign.new(campaign.store)
		_enter_game())
	_button(box, "続きから（オートセーブ）", _load.bind(0), not campaign.store.load_slot(0).is_empty())
	for slot in range(1, 4):
		_button(box, "手動スロット %d を読む" % slot, _load.bind(slot), not campaign.store.load_slot(slot).is_empty())

func _load(slot: int) -> void:
	if campaign.load_slot(slot):
		_enter_game()

func _enter_game() -> void:
	on_title = false
	paused = false
	accumulator = 0.0
	selected = -2
	_render()

func _save_controls(box: Control) -> void:
	var row := _row(box)
	for slot in range(1, 4):
		_button(row, "保存 %d" % slot, _manual_save.bind(slot))
	_button(row, "タイトルへ", func() -> void:
		on_title = true
		_render())

func _manual_save(slot: int) -> void:
	if campaign.save(slot) == OK:
		status.text = "スロット %d に保存しました。" % slot
	else:
		status.text = "保存できませんでした（エラー %d）。" % campaign.save_error

func _day_heading() -> String:
	return "%d / 7 日目    資金 ¥%d    評判 ★%.2f" % [campaign.state.day, campaign.state.funds, campaign.state.stars]

func _message(box: Control) -> void:
	status = _label(box, "", 14, true)
	status.text = "オートセーブに失敗しました。" if campaign.save_error != OK else campaign.state.notice

func _management() -> void:
	var head := _fixed_box(Vector2(32, 25))
	_label(head, "開店準備", 28)
	_label(head, _day_heading(), 18)
	_label(head, "次の解放  座敷席（評判 ★2.00）" if not campaign.state.tatami else "座敷席を配置できます", 14)
	var box := _panel(Rect2(652, 20, 408, 596))
	var tabs := _row(box)
	for title in ["メニュー", "配置", "常連名鑑"]:
		_button(tabs, title, _change_tab.bind(title), title != open_tab)
	var body := _scroll(box, 375)
	match open_tab:
		"メニュー": _menu_tab(body)
		"配置": _placement_tab(body)
		"常連名鑑": _regular_tab(body)
	_button(box, "営業を始める", func() -> void:
		campaign.open_shop()
		accumulator = 0.0
		paused = false
		_render())
	_save_controls(box)
	_message(box)

func _change_tab(tab: String) -> void:
	open_tab = tab
	selected = -2
	_render()

func _menu_tab(body: VBoxContainer) -> void:
	_label(body, "提供中 %d / 20品" % campaign.state.prices.size(), 19)
	for index in campaign.catalog.size():
		var item: Dictionary = campaign.catalog[index]
		if campaign.state.prices.has(index):
			_label(body, "%s　推奨 ¥%d" % [item.name, item.price], 15)
			var spin := SpinBox.new()
			spin.min_value = 100
			spin.max_value = 9999
			spin.value = campaign.state.prices[index]
			spin.suffix = "円"
			spin.get_line_edit().text_submitted.connect(func(_entered: String) -> void: spin.apply())
			spin.value_changed.connect(func(value: float) -> void: campaign.set_price(index, int(value)))
			body.add_child(spin)
		else:
			_button(body, "%s　★%.1f / ¥%d" % [item.name, item.stars, item.fee],
				_purchase.bind(index), campaign.can_purchase(index))

func _purchase(index: int) -> void:
	if campaign.purchase(index):
		_render()

func _placement_tab(body: VBoxContainer) -> void:
	_label(body, "家具を選び、緑のマスをクリックして配置します。", 15, true)
	for index in campaign.state.tables.size():
		_button(body, ("テーブル %d" % (index + 1)) if index < 3 else "座敷席", _select.bind(index), selected != index)
	_button(body, "観葉植物", _select.bind(-1), selected != -1)
	if campaign.state.tables.size() == 3:
		_button(body, "座敷席を置く" if campaign.state.tatami else "座敷席は評判 ★2.00 で解放",
			_select.bind(3), campaign.state.tatami and selected != 3)
	var row := _row(body)
	_button(row, "取り消し", _history.bind(true), not campaign.undo_stack.is_empty())
	_button(row, "やり直し", _history.bind(false), not campaign.redo_stack.is_empty())

func _select(index: int) -> void:
	selected = index
	_valid_cells()
	_render()

func _history(undo: bool) -> void:
	campaign.restore_placement(undo)
	_valid_cells()
	_render()

func _valid_cells() -> void:
	valid_cells.clear()
	if selected < -1:
		return
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var cell := Vector2i(x, y)
			if campaign.can_place(selected, cell):
				valid_cells[cell] = true

func _regular_tab(body: VBoxContainer) -> void:
	_label(body, "来店したお客さん", 20)
	for profile in campaign.state.profiles:
		if profile.visits == 0:
			continue
		var seat: int = profile.seat
		var preferred := "カウンター %d" % (seat + 1) if seat < 6 else ("座敷席" if seat == 9 else "テーブル %d" % (seat - 5))
		_label(body, "%s　%s" % [profile.name, "常連" if profile.loyalty >= Campaign.REGULAR_LEVEL else "顔なじみ"], 19)
		_label(body, "%d回来店　常連度 %d / 100　%s\n好物　%s" % [profile.visits, profile.loyalty, preferred, profile.favorite], 15)
	if campaign.state.day == 1:
		_label(body, "営業後に来店したお客さんの好みを確認できます。", 15, true)

func _service() -> void:
	var box := _fixed_box(Vector2(32, 22))
	_label(box, _day_heading(), 19)
	hud = _label(box, "", 23)
	var footer := _panel(Rect2(24, 509, 1032, 103))
	var row := _row(footer)
	var pause := _button(row, "再開" if paused else "ポーズ", _toggle_pause)
	pause.custom_minimum_size.x = 90
	for factor in [1, 2, 4]:
		_button(row, "×%d" % factor, _set_speed.bind(factor), speed != factor)
	_save_controls(row)
	_message(footer)
	_update_hud()

func _toggle_pause() -> void:
	paused = not paused
	_render()

func _set_speed(factor: int) -> void:
	speed = factor
	_render()

func _update_hud() -> void:
	var sim := campaign.sim
	var time := mini(int(sim.minute), sim.CLOSE)
	hud.text = "%02d:%02d    本日売上 ¥%d    店内 %d人" % [time / 60, time % 60, sim.revenue, sim.headcount()]

func _process(delta: float) -> void:
	if on_title or campaign.state.stage != "service" or paused or campaign.pending != "" or capture_mode:
		return
	accumulator += minf(delta, 0.25) * speed * 1.4
	while accumulator >= Campaign.Simulation.STEP:
		campaign.step()
		accumulator -= Campaign.Simulation.STEP
		if campaign.pending != "" or campaign.state.stage != "service":
			_render()
			return
	_update_hud()
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if on_title or campaign.pending != "":
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and campaign.state.stage == "service":
		_toggle_pause()
		get_viewport().set_input_as_handled()
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if _editing() and open_tab == "配置" and selected >= -1:
		var relative: Vector2 = (event.position - PLACEMENT_OFFSET) / PLACEMENT_SCALE - ORIGIN
		var cell := Vector2i(roundi(relative.y / 32.0 + relative.x / 64.0),
			roundi(relative.y / 32.0 - relative.x / 64.0))
		if campaign.move(selected, cell):
			_valid_cells()
			_render()
	elif campaign.state.stage == "service":
		for person in people:
			if (person.point - Vector2(0, 17)).distance_to(event.position) < 20:
				status.text = person.detail
				break

func _event_dialog() -> void:
	var shade := ColorRect.new()
	shade.size = Vector2(1080, 640)
	shade.color = Color(0.10, 0.07, 0.07, 0.73)
	ui.add_child(shade)
	var data: Dictionary = Events.EVENTS[campaign.pending]
	var box := _panel(Rect2(255, 176, 570, 242))
	_label(box, data.title, 27)
	var description: String = data.text
	if campaign.pending == "birthday":
		description = "%sさんが、今日は誕生日だと教えてくれました。" % campaign.state.profiles[campaign._birthday_guest()].name
	_label(box, description, 17, true)
	for index in data.choices.size():
		var effect: Dictionary = data.choices[index]
		_button(box, effect.label, _choose.bind(index), campaign.state.funds >= int(effect.get("fee", 0)))

func _choose(index: int) -> void:
	campaign.choose(index)
	_render()

func _settlement() -> void:
	var box := _panel(Rect2(35, 22, 1010, 595))
	_label(box, "%d日目の閉店精算" % campaign.state.day, 30)
	_label(box, _day_heading(), 18)
	var report: Dictionary = campaign.state.history.back()
	var row := _row(box)
	row.add_theme_constant_override("separation", 65)
	var finance := VBoxContainer.new()
	row.add_child(finance)
	_label(finance, "売上          ¥%d\n食材原価   ¥%d\n人件費      ¥%d\n固定費      ¥%d\n純益          ¥%d" %
		[report.sales, report.ingredients, report.wages, report.fixed, report.net], 19)
	_label(finance, "客数 %d人（会計 %d人）" % [report.arrived, report.paid], 16)
	var satisfaction := VBoxContainer.new()
	row.add_child(satisfaction)
	_label(satisfaction, "平均満足度 %.1f / 100" % report.satisfaction, 20)
	var keys := {"quality": "料理の質", "price": "価格納得感", "wait": "待ち時間", "service": "接客", "ambience": "雰囲気・混雑"}
	for key in keys:
		_label(satisfaction, "%s  %+.1f" % [keys[key], report.breakdown[key]], 15)
	var dishes := VBoxContainer.new()
	row.add_child(dishes)
	_label(dishes, "人気メニュー TOP 3", 20)
	for index in report.top.size():
		_label(dishes, "%d. %s　%d品" % [index + 1, report.top[index].name, report.top[index].count])
	_label(dishes, "新しい常連　%s" % ("なし" if report.regulars.is_empty() else "、".join(report.regulars)), 14)
	var hourly := _row(box)
	_label(hourly, "時間帯別売上", 15)
	for index in report.hourly.size():
		_label(hourly, "%d時 ¥%d" % [17 + index, report.hourly[index]], 14)
	for result in report.events:
		_label(box, result, 15, true)
	_message(box)
	_button(box, "7日間の総括を見る" if campaign.state.day == 7 else "翌日の開店準備へ", func() -> void:
		campaign.leave_settlement()
		_render())
	_save_controls(box)

func _complete() -> void:
	var box := _panel(Rect2(105, 37, 870, 560))
	_label(box, "7営業日の総括", 34)
	_label(box, "最終資金 ¥%d    最終評判 ★%.2f%s" % [campaign.state.funds, campaign.state.stars,
		"    座敷席を解放" if campaign.state.tatami else ""], 21)
	var sales := 0
	var net := 0
	var guests := 0
	var day := 0
	for record in campaign.state.history:
		day += 1
		sales += record.sales
		net += record.net
		guests += record.arrived
		_label(box, "%d日目    売上 ¥%d    純益 ¥%d    客数 %d人    評判 ★%.2f" % [
			day, record.sales, record.net, record.arrived, record.stars])
	_label(box, "累計売上 ¥%d    営業純益 ¥%d    来店 %d人" % [sales, net, guests], 19)
	var names := []
	for profile in campaign.state.profiles:
		if profile.loyalty >= Campaign.REGULAR_LEVEL:
			names.append(profile.name)
	_label(box, "常連 %d人    メニュー費・仕入れ手付金 ¥%d    提供メニュー %d品" % [
		names.size(), campaign.state.management_cost, campaign.state.prices.size()])
	_save_controls(box)
	_message(box)

func _point(cell: Vector2) -> Vector2:
	var point := ORIGIN + Layout.project(cell)
	return point * PLACEMENT_SCALE + PLACEMENT_OFFSET if _editing() else point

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
	if on_title or campaign.state.stage in ["settlement", "complete"]:
		return
	var editing := _editing()
	var scale_factor := PLACEMENT_SCALE if editing else 1.0
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var shade := Color("#654939") if x % 2 == 0 else Color("#705140")
			if editing and selected != -2:
				shade = Color("#567352") if valid_cells.has(Vector2i(x, y)) else Color("#6b4141")
			_diamond(_point(Vector2(x, y)), 30.6 * scale_factor, 15.3 * scale_factor, shade)
	for x in Layout.SIZE.x:
		_block(_point(Vector2(x, -1)), 32 * scale_factor, 16 * scale_factor, 35 * scale_factor, Color("#634450"))
	for y in Layout.SIZE.y:
		_block(_point(Vector2(-1, y)), 32 * scale_factor, 16 * scale_factor, 35 * scale_factor, Color("#73505a"))
	for cell in Layout.ENTRY_QUEUE + Layout.PAY_QUEUE:
		_diamond(_point(Vector2(cell)), 9, 4, Color("#95705a"))
	_diamond(_point(Vector2(Layout.ENTRY)), 30 * scale_factor, 14 * scale_factor, Color("#957044"))
	_diamond(_point(Vector2(Layout.PICKUP)), 27 * scale_factor, 12 * scale_factor, Color("#7b8e69"))

	var entries: Array[Dictionary] = []
	var simulation := campaign.sim
	for object in Layout.furniture(campaign.state.tables, campaign.state.decor):
		entries.append({"point": _point(Vector2(object.cell)), "kind": object.kind})
	for party in (simulation.parties if simulation != null else []):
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
			var profile: Dictionary = {}
			if party.regular >= 0:
				profile = campaign.state.profiles[party.regular]
			var regular: bool = int(profile.get("loyalty", 0)) >= Campaign.REGULAR_LEVEL
			entries.append({"point": point, "color": Color("#cba96a") if regular else CUSTOMER_COLORS[party.kind],
				"detail": "%s　%s" % [profile.get("name", "お客さん"), STATUS[party.state]],
				"state": party.state if i == 0 else -1, "seated": seated, "role": party.kind})
	for worker in (simulation.hall + simulation.kitchen if simulation != null else []):
		entries.append({"point": _point(worker.body.position),
			"color": Color("#be524e") if worker.station.is_empty() else Color("#4a9b83"),
			"state": -1, "seated": false, "role": 3,
			"detail": ("ホール" if worker.station.is_empty() else "厨房") + ("　待機中" if worker.task.is_empty() else "　作業中")})
	people = entries.filter(func(item: Dictionary) -> bool: return item.has("detail"))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.point.y < b.point.y)
	for item in entries:
		var point: Vector2 = item.point
		if item.has("kind"):
			var low: bool = item.kind in ["chair", "tatami"]
			var width := 12 if item.kind in ["chair", "decor"] else 27
			_block(point, width * scale_factor, width * 0.48 * scale_factor, (7 if low else 20) * scale_factor, FURNITURE_COLORS[item.kind])
		else:
			_draw_person(point, item)
	var font := japanese_font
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
		draw_string(japanese_font, point + Vector2(-13, -height - 20), STATUS[person.state],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fff1ce"))
