extends Node2D

const Layout = preload("res://data/layout.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Management = preload("res://data/management.gd")
const Events = preload("res://data/events.gd")
const ShopArt = preload("res://scripts/shop_art.gd")
const ShopAudio = preload("res://scripts/shop_audio.gd")
const CAPTURE = preload("res://scripts/capture.gd")
const ORIGIN := Vector2(426, 140)
const PLACEMENT_SCALE := 0.76
const PLACEMENT_OFFSET := Vector2(-24, 55)
const STATUS := ["入口待ち", "案内中", "注文待ち", "料理待ち", "飲食中", "会計待ち", "退店中"]
const CUSTOMER_COLORS := [Color("#7489ab"), Color("#c39157"), Color("#bd7494"), Color("#9db658"), Color("#8172bd"), Color("#51aab7")]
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
var japanese_font := preload("res://fonts/NotoSansCJKjp-Game.otf")
var speed := 1
var paused := false
var accumulator := 0.0
var open_tab := "メニュー"
var selected := -2
var furniture_kind := ""
var furniture_id := 0
var ingredient := 0
var method := 0
var scroll: ScrollContainer
var scroll_offset := 0
var valid_cells := {}
var people: Array[Dictionary] = []
var capture_mode := false
var art := ShopArt.new()
var audio := ShopAudio.new()
var animation_time := 0.0

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#20191a"))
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
	add_child(audio)
	_render()
	capture_mode = "--capture" in OS.get_cmdline_user_args()
	if capture_mode:
		CAPTURE.run(self)

func _editing() -> bool:
	return not on_title and campaign.state.stage == "management"

func _render() -> void:
	var service: bool = not on_title and campaign.state.stage == "service"
	audio.set_service(service)
	if service and campaign.sim != null and not campaign.sim.sound.is_connected(audio.play_effect):
		campaign.sim.sound.connect(audio.play_effect)
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()
	if scroll != null and is_instance_valid(scroll):
		scroll_offset = scroll.scroll_vertical
	scroll = null
	hud = null
	status = null
	if on_title:
		_title()
	else:
		match campaign.state.stage:
			"management": _management()
			"service": _service()
			"settlement": _settlement()
			"interim": _summary()
			"complete", "bankrupt": _summary()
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
	var box := _panel(Rect2(42, 110, 355, 380))
	_label(box, "居酒屋ほろよい堂", 32)
	_label(box, "30営業日で店の評判を星3に上げる", 18)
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
	furniture_kind = ""
	if scroll != null:
		scroll.scroll_vertical = 0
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
	return "%d / %d 日目    資金 ¥%d    評判 ★%.2f" % [campaign.state.day, Campaign.DAYS, campaign.state.funds, campaign.state.stars]

func _message(box: Control) -> void:
	status = _label(box, "", 14, true)
	status.text = "オートセーブに失敗しました。" if campaign.save_error != OK else campaign.state.notice
	if campaign.state.funds < 0 and campaign.state.stage in ["management", "settlement", "interim"] and "マイナス" not in status.text:
		status.text = ("資金がマイナスです。営業を続けて立て直せます。" if status.text.is_empty()
			else status.text + "\n資金がマイナスです。営業を続けて立て直せます。")

func _management() -> void:
	var head := _fixed_box(Vector2(32, 25))
	_label(head, "開店準備", 28)
	_label(head, _day_heading(), 18)
	_label(head, _next_unlock(), 14)
	var box := _panel(Rect2(652, 20, 408, 596))
	var tabs := _row(box)
	for title in ["メニュー", "開発", "採用・育成", "配置"]:
		_button(tabs, title, _change_tab.bind(title), title != open_tab)
	tabs = _row(box)
	for title in ["図鑑", "常連名鑑", "宣伝"]:
		_button(tabs, title, _change_tab.bind(title), title != open_tab)
	var body := _scroll(box, 330)
	scroll = body.get_parent()
	scroll.set_deferred("scroll_vertical", scroll_offset)
	match open_tab:
		"メニュー": _menu_tab(body)
		"配置": _placement_tab(body)
		"常連名鑑": _regular_tab(body)
		"開発": _development_tab(body)
		"採用・育成": _staff_tab(body)
		"図鑑": _collection_tab(body)
		"宣伝": _promotion_tab(body)
	_button(box, "営業を始める", func() -> void:
		campaign.open_shop()
		accumulator = 0.0
		paused = false
		_render())
	_save_controls(box)
	_message(box)

func _next_unlock() -> String:
	if not campaign.state.tatami:
		return "次の解放　座敷席まで ★%.2f" % (2.0 - campaign.state.stars)
	var sales := campaign.total_sales()
	for station in Management.UPGRADES:
		var spec: Array = Management.UPGRADES[station]
		if campaign.state.stars < spec[2] or sales < spec[3]:
			return "%s Lv2まで　評判 ★%.2f・売上 ¥%d" % [
				spec[0], maxf(0, spec[2] - campaign.state.stars), maxi(0, spec[3] - sales)]
	for id in Management.DECOR.size():
		var spec: Array = Management.DECOR[id]
		if not campaign.furniture_unlocked("decor", id):
			return "%sの解放まで ★%.2f" % [spec[0], spec[3] - campaign.state.stars]
	return "30日目の目標　評判 ★3.00"

func _change_tab(tab: String) -> void:
	open_tab = tab
	selected = -2
	furniture_kind = ""
	if scroll != null:
		scroll.scroll_vertical = 0
	_render()

func _menu_tab(body: VBoxContainer) -> void:
	_label(body, "提供中 %d / 40品" % campaign.state.prices.size(), 19)
	if campaign.state.opening_effects.get("seasonal", false):
		_label(body, "本日限定　初鰹のたたき ¥950", 15)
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
		elif not item.has("trial"):
			_button(body, "%s　★%.1f / ¥%d" % [item.name, item.stars, item.fee],
				_purchase.bind(index), campaign.can_purchase(index))

func _purchase(index: int) -> void:
	if campaign.purchase(index):
		_render()

func _development_tab(body: VBoxContainer) -> void:
	_label(body, "試作 ¥%d／1日1回" % Management.TRIAL_COST, 20)
	var row := _row(body)
	for spec in [[Management.INGREDIENTS, ingredient], [Management.METHODS, method]]:
		var picker := OptionButton.new()
		for entry in spec[0]:
			picker.add_item(entry)
		picker.select(spec[1])
		row.add_child(picker)
		if spec[0] == Management.INGREDIENTS:
			picker.item_selected.connect(func(index: int) -> void:
				ingredient = index
				_render())
		else:
			picker.item_selected.connect(func(index: int) -> void:
				method = index
				_render())
	var key := ingredient * Management.METHODS.size() + method
	if campaign.state.trials.has(key):
		_label(body, campaign.state.trials[key].text, 16, true)
	else:
		if campaign.state.trial_day == campaign.state.day:
			_label(body, "本日の試作は終了しました。", 15)
		_button(body, "試作する", func() -> void:
			campaign.trial(ingredient, method)
			_render(), campaign.state.trial_day != campaign.state.day and campaign.state.funds >= Management.TRIAL_COST)

func _promotion_tab(body: VBoxContainer) -> void:
	var day: int = campaign.state.day
	var tomorrow := campaign.active_promotions(day + 1)
	var scheduled := tomorrow.filter(func(entry: Dictionary) -> bool: return entry.has("id"))
	_label(body, "明日から有効。重ねがけは合計%d件まで（明日 %d件）。" % [Management.PROMOTION_LIMIT, scheduled.size()], 15, true)
	for id in Management.PROMOTIONS:
		var offer: Dictionary = Management.PROMOTIONS[id]
		_label(body, "%d日間、%sが来店しやすくなります。" % [offer.days, offer.audience], 14, true)
		_button(body, "%s  ¥%d" % [offer.label, offer.fee], _manage.bind(campaign.promote.bind(id)), campaign.can_promote(id))
	for entry in campaign.state.promotions:
		if entry.has("id") and entry.end > day:
			_label(body, "%s　%d〜%d日目" % [Management.PROMOTIONS[entry.id].label, entry.start, entry.end - 1], 14)

func _worker_label(worker: Dictionary) -> String:
	var role: String = "ホール" if worker.role == "hall" else "厨房・" + Management.UPGRADES[worker.station][0]
	return "%s　%s　時給 ¥%d
%s %d　移動 %.1f　体力 %d
%s" % [
		worker.name, role, worker.wage, "接客" if worker.role == "hall" else "調理",
		roundi(minf(0.99, worker.skill + int(worker.xp) * 0.003) * 100),
		worker.speed, roundi(worker.stamina * 100), Management.TRAITS[worker["trait"]]]

func _staff_tab(body: VBoxContainer) -> void:
	var staff: Array = campaign.state.staff
	_label(body, "在籍 %d / %d名　研修 ¥%d／人" % [staff.size(), Management.STAFF_LIMIT, Management.TRAINING_COST], 19)
	_label(body, "ホールと厨房にそれぞれ1名以上必要です。", 14, true)
	var jobs := campaign.jobs()
	_label(body, "本日の求人（%d名）" % jobs.size(), 18)
	for candidate in jobs:
		_label(body, _worker_label(candidate), 15, true)
		_button(body, "採用 ¥%d" % candidate.fee, _manage.bind(campaign.hire.bind(candidate.id)),
			staff.size() < Management.STAFF_LIMIT and campaign.state.funds >= candidate.fee)
	_label(body, "在籍スタッフ", 18)
	for worker in staff:
		_label(body, _worker_label(worker) + "
経験値 %d" % worker.xp, 15, true)
		var row := _row(body)
		var peers := staff.filter(func(person: Dictionary) -> bool: return person.role == worker.role)
		_button(row, "研修", _manage.bind(campaign.train.bind(worker.id)),
			campaign.state.funds >= Management.TRAINING_COST and worker.get("trained_day", 0) != campaign.state.day)
		_button(row, "解雇", _manage.bind(campaign.dismiss.bind(worker.id)), peers.size() > 1)

func _manage(action: Callable) -> void:
	if action.call():
		_render()

func _collection_tab(body: VBoxContainer) -> void:
	_label(body, "相性 %d / %d組" % [campaign.state.pairings.size(), Management.PAIRINGS.size()], 18)
	if campaign.state.pairings.is_empty():
		_label(body, "料理とお酒を一緒に出すと、相性が見つかることがあります。", 15, true)
	for dish in campaign.state.pairings:
		_label(body, "%s × %s" % [dish, campaign.state.pairings[dish]], 15, true)
	_label(body, "メニュー %d / 40品" % campaign.state.prices.size(), 18)
	for dish in campaign.active_menu():
		_label(body, dish.name + ("（開発）" if dish.has("trial") else ""), 15)
	_label(body, "試作の記録", 18)
	for key in campaign.state.trials:
		_label(body, "%s × %s
%s" % [Management.INGREDIENTS[int(key) / Management.METHODS.size()],
			Management.METHODS[int(key) % Management.METHODS.size()], campaign.state.trials[key].text], 15, true)

func _placement_tab(body: VBoxContainer) -> void:
	_label(body, "家具を選び、緑のマスをクリックして配置します。", 15, true)
	if selected >= -1 and valid_cells.is_empty():
		_label(body, "配置できる場所がありません。先に周りの家具を移動または撤去してください。", 15, true)
	var row := _row(body)
	_button(row, "取り消し", _history.bind(true), not campaign.undo_stack.is_empty())
	_button(row, "やり直し", _history.bind(false), not campaign.redo_stack.is_empty())
	_button(body, "観葉植物", _select.bind("", -1), furniture_kind != "" or selected != -1)
	_label(body, "家具の購入", 18)
	for kind in Management.SEATS:
		var spec: Array = Management.SEATS[kind]
		_furniture_offer(body, kind, 0, spec[0], "¥%d　★%.1f" % [spec[1], spec[2]])
	for id in Management.DECOR.size():
		var spec: Array = Management.DECOR[id]
		_furniture_offer(body, "decor", id, spec[0], "¥%d　雰囲気 +%d　★%.1f" % [spec[1], spec[2], spec[3]])
	_label(body, "厨房設備", 18)
	for station in Management.UPGRADES:
		var spec: Array = Management.UPGRADES[station]
		var installed: bool = campaign.state.equipment.has(station)
		_button(body, "%s Lv2　%s" % [spec[0], "設置済み" if installed else "¥%d" % spec[1]],
			_manage.bind(campaign.upgrade.bind(station)), campaign.can_upgrade(station))
		if not installed:
			_label(body, "条件　評判 ★%.1f・累計売上 ¥%d" % [spec[2], spec[3]], 14)
	_label(body, "設置済みの家具", 18)
	for kind in ["counter", "table", "tatami", "decor"]:
		var key: String = {"counter": "counters", "table": "tables", "tatami": "tatamis", "decor": "decorations"}[kind]
		var items: Array = campaign.state[key]
		for index in items.size():
			var name: String = Management.DECOR[items[index].id][0] if kind == "decor" else Management.SEATS[kind][0]
			var controls := _row(body)
			_button(controls, "%s %dを移動" % [name, index + 1], _select.bind(kind, index))
			_button(controls, "撤去", _remove_furniture.bind(kind, index),
				kind == "decor" or campaign.state.counters.size() + campaign.state.tables.size() + campaign.state.tatamis.size() > 1)

func _furniture_offer(body: Control, kind: String, id: int, name: String, details: String) -> void:
	_button(body, "%sを購入　%s" % [name, details], _select.bind(kind, -1, id),
		campaign.furniture_unlocked(kind, id) and campaign.state.funds >= campaign.furniture_cost(kind, id))

func _remove_furniture(kind: String, index: int) -> void:
	if campaign.remove_furniture(kind, index):
		_select("", -2)

func _select(kind: String, index: int, id: int = 0) -> void:
	furniture_kind = kind
	selected = index
	furniture_id = id
	_valid_cells()
	_render()

func _history(undo: bool) -> void:
	campaign.restore_placement(undo)
	_select("", -2)

func _valid_cells() -> void:
	valid_cells.clear()
	if selected < -1:
		return
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var cell := Vector2i(x, y)
			var valid := campaign.can_place(selected, cell) if furniture_kind.is_empty() else campaign.can_edit_furniture(furniture_kind, selected, cell, furniture_id)
			if valid:
				valid_cells[cell] = true

func _regular_tab(body: VBoxContainer) -> void:
	_label(body, "来店したお客さん", 20)
	var groups := Layout.seat_groups(campaign.state.tables, campaign.layout_options())
	var weekdays := ["月", "火", "水", "木", "金", "土", "日"]
	for profile in campaign.state.profiles:
		if profile.visits == 0:
			continue
		var seat := groups.find_custom(func(group: Dictionary) -> bool: return group.cell == profile.get("seat_cell") and group.kind == profile.get("seat_kind"))
		var preferred: String = Management.SEATS[groups[seat].kind][0] if seat >= 0 else "未定"
		_label(body, "%s　%s" % [profile.name, "常連" if profile.loyalty >= Campaign.REGULAR_LEVEL else "顔なじみ"], 19)
		_label(body, "%d回来店　常連度 %d / 100　%s\n好物　%s" % [profile.visits, profile.loyalty, preferred, profile.favorite], 15)
		_label(body, "%s曜・%d時ごろによく来店" % [weekdays[profile.weekday], profile.hour], 14)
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
	animation_time += delta * speed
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
		var changed := campaign.move(selected, cell) if furniture_kind.is_empty() else campaign.edit_furniture(furniture_kind, selected, cell, furniture_id)
		if changed:
			if furniture_kind != "" and selected == -1:
				_select("", -2)
			else:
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
		_button(box, effect.label, _choose.bind(index), int(effect.get("fee", 0)) == 0 or campaign.state.funds >= int(effect.get("fee", 0)))

func _choose(index: int) -> void:
	campaign.choose(index)
	_render()

func _settlement() -> void:
	var box := _panel(Rect2(35, 22, 1010, 595))
	_label(box, "%d日目の閉店精算" % campaign.state.day, 30)
	_label(box, _day_heading(), 18)
	var report: Dictionary = campaign.state.history.back()
	if campaign.state.day == Campaign.DAYS:
		_label(box, "表示中の残高には今月の家賃 ¥%d を反映済みです。" % Campaign.RENT, 14)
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
	var next := "翌日の開店準備へ"
	if campaign.state.day == Campaign.INTERIM_DAY:
		next = "7日間の中間報告を見る"
	elif campaign.state.day == Campaign.DAYS:
		next = "月次精算を見る"
	_button(box, next, func() -> void:
		if campaign.state.day == Campaign.INTERIM_DAY:
			campaign.show_interim()
		else:
			campaign.leave_settlement()
		_render())
	_save_controls(box)

func _summary() -> void:
	var box := _panel(Rect2(105, 37, 870, 560))
	var interim: bool = campaign.state.stage == "interim"
	var bankrupt: bool = campaign.state.stage == "bankrupt"
	var month: Dictionary = campaign.state.month
	var heading := "7営業日の中間報告" if interim else ("閉店" if bankrupt else "30営業日の総括・月次精算")
	_label(box, heading, 32)
	_label(box, _day_heading(), 20)
	if not month.is_empty():
		_label(box, "家賃 ¥%d　経営費 ¥%d　月間収支 ¥%d" % [month.rent, month.management, month.net], 18)
	var details := _scroll(box, 300)
	var net := 0
	var guests := 0
	for index in campaign.state.history.size():
		var record: Dictionary = campaign.state.history[index]
		net += record.net
		guests += record.arrived
		_label(details, "%d日目　売上 ¥%d　純益 ¥%d　客数 %d人　評判 ★%.2f" % [
			index + 1, record.sales, record.net, record.arrived, record.stars])
	_label(box, "累計売上 ¥%d　営業純益 ¥%d　来店 %d人" % [campaign.total_sales(), net, guests], 18)
	if interim:
		_button(box, "8日目の開店準備へ", func() -> void:
			campaign.leave_settlement()
			_render())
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
	if on_title:
		var background: Texture2D = art.textures.get("title")
		if background != null:
			draw_texture_rect(background, Rect2(275, 29, 790, 527), false)
		return
	if campaign.state.stage in ["settlement", "interim", "complete", "bankrupt"]:
		return
	var editing := _editing()
	var scale_factor := PLACEMENT_SCALE if editing else 1.0
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var shade := Color("#654939") if x % 2 == 0 else Color("#705140")
			var point := _point(Vector2(x, y))
			if not art.draw_part(self, "floor%d" % ((x * 7 + y * 3 + x * y) % 3), point, scale_factor):
				_diamond(point, 30.6 * scale_factor, 15.3 * scale_factor, shade)
			if editing and selected != -2:
				var highlight := Color("#567352") if valid_cells.has(Vector2i(x, y)) else Color("#6b4141")
				highlight.a = 0.62
				_diamond(point, 30.6 * scale_factor, 15.3 * scale_factor, highlight)
	for x in Layout.SIZE.x:
		var point := _point(Vector2(x, -1))
		if not art.draw_part(self, "wall", point, scale_factor):
			_block(point, 32 * scale_factor, 16 * scale_factor, 35 * scale_factor, Color("#634450"))
	for y in Layout.SIZE.y:
		var point := _point(Vector2(-1, y))
		if not art.draw_part(self, "wall", point, scale_factor):
			_block(point, 32 * scale_factor, 16 * scale_factor, 35 * scale_factor, Color("#73505a"))
	for cell in Layout.ENTRY_QUEUE + Layout.PAY_QUEUE:
		_diamond(_point(Vector2(cell)), 9, 4, Color("#95705a"))
	_diamond(_point(Vector2(Layout.ENTRY)), 30 * scale_factor, 14 * scale_factor, Color("#957044"))
	if not art.draw_part(self, "pickup", _point(Vector2(Layout.PICKUP)), scale_factor):
		_diamond(_point(Vector2(Layout.PICKUP)), 27 * scale_factor, 12 * scale_factor, Color("#7b8e69"))

	var entries: Array[Dictionary] = []
	var simulation := campaign.sim if not editing else null
	var furniture: Array = simulation.furniture if simulation != null else Layout.furniture(
		campaign.state.tables, campaign.state.decor, campaign.layout_options())
	var groups: Array = simulation.seats if simulation != null else Layout.seat_groups(campaign.state.tables, campaign.layout_options())
	var mats := {}
	for group in groups:
		if group.kind == "tatami":
			mats[group.cell] = true
			for seat in group.seats:
				mats[seat.cell] = true
	for cell in mats:
		art.draw_part(self, "mat", _point(Vector2(cell)), scale_factor)
	for object in furniture:
		entries.append({"point": _point(Vector2(object.cell)), "kind": object.kind, "decor_id": object.get("decor_id", 0)})
	entries.append({"point": _point(Vector2(Layout.ENTRY)), "kind": "entry"})
	for party in (simulation.parties if simulation != null else []):
		if party.state == Simulation.State.DONE:
			continue
		for i in party.members.size():
			var member = party.members[i]
			var cell: Vector2 = member.position
			var facing: Vector2i = member.facing
			var seated: bool = party.state in [Simulation.State.ORDER, Simulation.State.FOOD, Simulation.State.EAT]
			if seated:
				var group: Dictionary = simulation.seats[party.seat_group]
				cell = Vector2(group.seats[i].cell)
				facing = Vector2i(group.cell) - Vector2i(cell)
				if facing.y != 0:
					facing = Vector2i(0, signi(facing.y))
			var point := _point(cell)
			if not seated:
				point.x += (i - (party.members.size() - 1) * 0.5) * 7
			var profile: Dictionary = {}
			if party.regular >= 0:
				profile = campaign.state.profiles[party.regular]
			var regular: bool = int(profile.get("loyalty", 0)) >= Campaign.REGULAR_LEVEL
			entries.append({"point": point, "color": Color("#cba96a") if regular else CUSTOMER_COLORS[party.kind],
				"detail": "%s　%s" % [profile.get("name", "お客さん"), STATUS[party.state]],
				"sprite": ShopArt.guest(party.kind, i), "facing": ShopArt.direction(facing),
				"action": ShopArt.action(member.moving and member.stalled == 0, seated, "", 0, party.intoxication >= 0.60),
				"offset": i * 0.11,
				"state": party.state if i == 0 else -1, "bubble": simulation.bubble_text(party) if i == 0 else "", "seated": seated, "role": party.kind, "staff": false})
	for worker in (simulation.hall + simulation.kitchen if simulation != null else []):
		var kitchen: bool = not worker.station.is_empty()
		var task: String = worker.task.get("kind", "cook" if not worker.task.is_empty() and worker.phase == 0 and kitchen else "")
		var facing: Vector2i = worker.body.facing
		if task == "cook" and not worker.body.moving:
			facing = Vector2i.UP
		entries.append({"point": _point(worker.body.position),
			"sprite": "kitchen" if kitchen else "hall", "facing": ShopArt.direction(facing),
			"action": ShopArt.action(worker.body.moving and worker.body.stalled == 0, false, task, worker.phase, false),
			"offset": entries.size() * 0.13,
			"color": Color("#be524e") if worker.station.is_empty() else Color("#4a9b83"),
			"state": -1, "seated": false, "role": 3, "staff": true,
			"detail": worker.name + ("　ホール" if worker.station.is_empty() else "　厨房") + ("　待機中" if worker.task.is_empty() else "　作業中")})
	people = entries.filter(func(item: Dictionary) -> bool: return item.has("detail"))
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.point.y < b.point.y or (a.point.y == b.point.y and a.has("kind") and not b.has("kind")))
	for item in entries:
		var point: Vector2 = item.point
		if item.has("kind"):
			var key: String = "decor%d" % item.decor_id if item.kind == "decor" else item.kind
			if art.draw_part(self, key, point, scale_factor):
				if simulation != null and item.kind in ["grill", "prep"] and simulation.active_equipment.get(item.kind, 0) > 0:
					var vapor: Texture2D = art.textures.get("smoke" if item.kind == "grill" else "steam")
					if vapor != null:
						var frame := int(animation_time * 7) % 4
						draw_texture_rect_region(vapor, Rect2(point - Vector2(7, 42 + frame), Vector2(16, 16)),
							Rect2(frame * 16, 0, 16, 16))
				continue
			if item.kind == "entry":
				continue
			var low: bool = item.kind in ["chair", "tatami"]
			var width := 12 if item.kind in ["chair", "decor"] else 27
			_block(point, width * scale_factor, width * 0.48 * scale_factor, (7 if low else 20) * scale_factor, FURNITURE_COLORS.get(item.kind, Color("#80685c")) if item.kind != "decor" else [
				Color("#6c915e"), Color("#c68146"), Color("#8b5275"), Color("#c3a574"),
				Color("#916844"), Color("#5b9da1")][item.decor_id])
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
	var rendered := art.draw_person(self, person.sprite, point, person.facing, person.action, animation_time + person.offset)
	if rendered:
		height = 24
	else:
		draw_rect(Rect2(point + Vector2(-width / 2.0, -height - 2), Vector2(width, height)), person.color)
		draw_rect(Rect2(point + Vector2(-7, -height - 15), Vector2(14, 14)), Color("#eac19f"))
		draw_rect(Rect2(point + Vector2(-8, -height - 17), Vector2(16, 5)), Color("#352831"))
		if person.staff:
			draw_rect(Rect2(point + Vector2(-2, -height - 1), Vector2(4, height - 1)), Color("#e4d8bf"))
	if person.state >= 0:
		var bubble: String = person.get("bubble", "")
		if not bubble.is_empty():
			var extent := japanese_font.get_string_size(bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var origin := point + Vector2(-extent.x / 2, -height - 40)
			draw_rect(Rect2(origin - Vector2(4, 2), extent + Vector2(8, 4)), Color("#3d2927"))
			draw_string(japanese_font, origin + Vector2(0, 11), bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fff1ce"))
		draw_string(japanese_font, point + Vector2(-13, -height - 20), STATUS[person.state],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fff1ce"))
