extends SceneTree

const Game = preload("res://main.tscn")
const Store = preload("res://scripts/save_store.gd")
var game: Node2D
var checks := 0
var failures := 0

func _initialize() -> void:
	_smoke.call_deferred()

func _press(caption: String) -> void:
	checks += 1
	for button in game.ui.find_children("*", "Button", true, false):
		if button.text == caption and not button.disabled:
			button.pressed.emit()
			return
	failures += 1
	print("FAIL: button unavailable: " + caption)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + description)

func _smoke() -> void:
	game = Game.instantiate()
	game.campaign.store = Store.new("user://phase3-ui-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_press("新しく始める")
	_press("宣伝")
	_press("SNS投稿  ¥1800")
	_check(game.campaign.active_promotions(2).size() == 1 and "2日目" in game.status.text, "promotion UI schedules only the next day")
	# Keep the first-week regression fixture comparable with the original campaign.
	game.campaign = game.Campaign.new(game.campaign.store)
	game._render()
	_press("配置")
	_press("観葉植物")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = game._point(Vector2.ZERO)
	game._unhandled_input(click)
	_check(game.campaign.state.decor == Vector2i.ZERO, "placement click")
	_press("取り消し")
	_press("やり直し")
	_press("メニュー")
	var prices: Array[Node] = game.ui.find_children("*", "SpinBox", true, false)
	if not prices.is_empty():
		var field: LineEdit = prices[0].get_line_edit()
		field.text = "1120"
		field.text_submitted.emit("1120")
	_check(game.campaign.state.prices[0] == 1120, "price editor connected")
	_press("営業を始める")
	_press("×4")
	_press("ポーズ")
	_check(game.paused and game.speed == 4, "service controls")
	_press("再開")
	for i in 3800:
		game._process(0.125)
		if game.campaign.state.stage == "settlement":
			break
	_check(game.campaign.state.stage == "settlement" and game.campaign.pending == "booking", "engine transitions to booking")
	_press("4名のコースを受ける")
	_check(game.campaign.state.booking == 4 and "予約" in game.status.text, "event result displayed")
	_press("保存 2")
	_press("タイトルへ")
	_press("手動スロット 2 を読む")
	_check(game.campaign.state.day == 1 and game.campaign.state.booking == 4, "manual load resumes settlement")
	_press("翌日の開店準備へ")
	_press("常連名鑑")
	_check(game.campaign.state.day == 2 and game.open_tab == "常連名鑑", "next day and roster")
	_press("タイトルへ")
	_press("続きから（オートセーブ）")
	_check(game.campaign.state.stage == "settlement" and game.campaign.state.day == 1, "automatic load")
	for day in range(2, 8):
		_press("翌日の開店準備へ")
		if game.campaign.pending == "sale":
			_press("まとめて取り置く（手付金 ¥1,200）")
		_press("営業を始める")
		for i in 3800:
			game._process(0.125)
			match game.campaign.pending:
				"drunk": _press("水を出して声をかける")
				"blog":
					_press("店のおすすめを紹介する")
					_check("閉店後" in game.status.text, "blog holds its result until close")
				"birthday": _press("好物を一皿出す")
			if game.campaign.state.stage == "settlement":
				break
		_check(game.campaign.state.day == day and game.campaign.state.stage == "settlement",
			"settlement screen for day %d" % day)
	_press("7日間の中間報告を見る")
	_check(game.campaign.state.stage == "interim", "interim screen")
	_press("8日目の開店準備へ")
	_check(game.campaign.state.day == 8 and game.campaign.state.stage == "management", "continue after interim")
	if not game.campaign.pending.is_empty():
		var choice: String = game.campaign.Events.EVENTS[game.campaign.pending].choices[0].label
		_press(choice)
	_press("開発")
	_press("試作する")
	_check(game.campaign.state.trials.get(0, {}).get("name") == "手羽の炭火焼き", "trial from management")
	_press("採用・育成")
	var candidate: Dictionary = game.campaign.jobs()[0]
	_press("採用 ¥%d" % candidate.fee)
	_check(game.campaign.state.staff.size() == 5, "hiring from staff tab")
	_press("図鑑")
	_check(game.open_tab == "図鑑" and not game.campaign.state.pairings.is_empty(), "collection tab")
	game.campaign.state.day = game.campaign.DAYS
	_press("営業を始める")
	for i in 3800:
		if game.campaign.state.stage != "service":
			break
		if not game.campaign.pending.is_empty():
			game.campaign.choose(0)
		game.campaign.step()
	game._render()
	_press("月次精算を見る")
	_check(game.campaign.state.stage == "complete" and game.campaign.state.month.rent == game.campaign.RENT, "monthly settlement screen")
	await process_frame
	var folder: String = game.campaign.store.folder
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	game.queue_free()
	await process_frame
	print("Phase 3 UI: %s (%d/%d checks)" % ["PASS" if failures == 0 else "FAIL", checks - failures, checks])
	quit(0 if failures == 0 else 1)
