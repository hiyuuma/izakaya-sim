extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")
const Store = preload("res://scripts/save_store.gd")
const Events = preload("res://data/events.gd")
const Simulation = preload("res://scripts/simulation.gd")
var failed := 0
var checks := 0
var root_path := ""

func _initialize() -> void:
	root_path = "user://phase3-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_run_week()
	_check_choices()
	_check_placement()
	_check_prices()
	print("Phase 3: %s (%d/%d checks)" % ["PASS" if failed == 0 else "FAIL", checks - failed, checks])
	_clean(root_path)
	quit(0 if failed == 0 else 1)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		print("FAIL: " + description)

func _clean(folder: String) -> void:
	for directory in DirAccess.get_directories_at(folder):
		_clean(folder.path_join(directory))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

func _run_week() -> void:
	var saves := Store.new(root_path.path_join("week"))
	var game := Campaign.new(saves)
	var ledger := 500000
	var applied := {}
	var purchased := 0
	for day in range(1, 8):
		if game.pending != "":
			applied[game.pending] = true
			game.choose(0)
			ledger -= 1200
		for index in range(10, 20):
			if game.purchase(index):
				ledger -= int(game.catalog[index].fee)
				purchased += 1
		_check(game.state.funds == ledger, "day %d opening funds" % day)
		game.open_shop()
		var longest_stop := 0.0
		var stopped := {}
		for i in 3800:
			if game.state.stage != "service":
				break
			if game.pending != "":
				var id := game.pending
				applied[id] = true
				game.choose(0)
				if id in ["blog", "birthday"]:
					var resumed := Campaign.new(saves)
					_check(resumed.load_slot(0), "load live auto-save")
					_check(resumed.tick == game.tick and resumed.state == game.state, "live event state restored")
					_check(resumed.sim.revenue == game.sim.revenue and resumed.sim.ingredient_cost == game.sim.ingredient_cost, "live replay amounts")
					_check(resumed.sim.random.state == game.sim.random.state, "live replay RNG")
					game = resumed
			var moving := {}
			for party in game.sim.parties:
				for body in party.members:
					if body.moving:
						moving[body] = body.position
			for worker in game.sim.hall + game.sim.kitchen:
				if worker.body.moving:
					moving[worker.body] = worker.body.position
			game.step()
			var next_stopped := {}
			for body in moving:
				if body.position == moving[body]:
					var duration := float(stopped.get(body, 0.0)) + Simulation.STEP
					next_stopped[body] = duration
					longest_stop = maxf(longest_stop, duration)
			stopped = next_stopped
		var sim := game.sim
		var ratio := float(sim.navigation.failures) / maxi(1, sim.navigation.moves)
		_check(sim.finished and sim.revenue > 0 and sim.arrived == sim.departed and ratio < 0.01
			and sim.navigation.moves > 0 and longest_stop < 30.0 and sim.ingredient_cost > 0
			and sim.served_rounds > 0 and sim.paid_guests > 0, "day %d service criteria" % day)
		if not sim.finished:
			return
		var report: Dictionary = game.state.history.back()
		var net := sim.revenue - sim.ingredient_cost - (1150 + 1100 + 1300 + 1200) * 7 - 3500
		ledger += net
		_check(report.net == net and report.funds == ledger and game.state.funds == ledger, "day %d settlement arithmetic" % day)
		_check(report.top.size() == 3 and report.breakdown.size() == 5, "settlement detail")
		print(("day=%d sales=%d ingredients=%d wages=%d fixed=%d net=%d funds=%d arrived=%d departed=%d paid=%d " +
			"satisfaction=%.2f moves=%d failures=%d (%.3f%%) max_stop=%.3fmin stars=%.4f menu=%d new_regulars=%s") % [
			day, sim.revenue, sim.ingredient_cost, report.wages, report.fixed, net, ledger, sim.arrived, sim.departed,
			sim.paid_guests, report.satisfaction, sim.navigation.moves, sim.navigation.failures,
			ratio * 100, longest_stop, game.state.stars, game.state.prices.size(), report.regulars])
		if game.pending != "":
			applied[game.pending] = true
			game.choose(0)
		var resumed := Campaign.new(saves)
		_check(resumed.load_slot(0) and resumed.state == game.state and resumed.pending == game.pending, "day %d settlement round-trip" % day)
		game = resumed
		if day == 7:
			game.show_interim()
			_check(game.state.stage == "interim" and game.state.history.size() == 7, "seven-day interim report")
		game.leave_settlement()
	_check(applied.size() == 5, "all five scheduled events")
	_check(game.state.day == 8 and game.state.stage == "management" and game.state.history.size() == 7, "continue past the seven-day report")
	_check(game.state.stars >= 2.0 and game.state.tatami, "star 2 and tatami unlock")
	_check(purchased == 10, "all ten new dishes available to purchase")
	var regulars := 0
	for profile in game.state.profiles:
		regulars += int(profile.loyalty >= Campaign.REGULAR_LEVEL)
	_check(regulars > 0, "regular roster established")
	print("week: purchased=%d scheduled_events=%s regulars=%d" % [purchased, applied.keys(), regulars])
	for slot in range(1, 4):
		_check(game.save(slot) == OK and game.save(slot) == OK, "manual slot %d writes two generations" % slot)
		var saved := Campaign.new(saves)
		_check(saved.load_slot(slot) and saved.state == game.state, "manual slot %d round-trip" % slot)
	var previous_state: Dictionary = game.state.duplicate(true)
	game.state.notice = "最新世代"
	_check(game.save(2) == OK, "new generation differs from previous")
	var corrupt := FileAccess.open(saves.folder.path_join("slot_2.save"), FileAccess.WRITE)
	corrupt.store_string("corrupt")
	corrupt.close()
	var fallback := Campaign.new(saves)
	_check(fallback.load_slot(2) and fallback.state == previous_state, "generation fallback")
	_check(fallback.save(2) == OK and fallback.load_slot(2), "rewrite after corruption")

func _check_choices() -> void:
	for id in ["booking", "drunk", "blog", "sale", "birthday"]:
		for index in 3:
			var game := Campaign.new(Store.new(root_path.path_join("events")))
			match id:
				"booking": game.state.stage = "settlement"
				"sale": pass
				_:
					for profile in game.state.profiles:
						profile.loyalty = 25
					game.open_shop()
					for i in 420:
						if game._birthday_guest() >= 0:
							break
						game.step()
			var effect: Dictionary = Events.EVENTS[id].choices[index]
			var funds: int = game.state.funds
			var ingredients := game.sim.ingredient_cost if game.sim != null else 0
			var guest := game._birthday_guest() if id == "birthday" else -1
			var loyalty := int(game.state.profiles[guest].loyalty) if guest >= 0 else 0
			_check(game.request_event(id), "%s/%d forced trigger" % [id, index])
			var result := game.choose(index)
			_check(result != "" and game.save_error == OK and game.pending == "" and id in game.state.handled
				and not game.request_event(id), "%s/%d applied once and autosaved" % [id, index])
			match id:
				"booking":
					_check(game.state.booking == effect.get("booking", 0) and is_equal_approx(game.state.stars, 1.0 + effect.get("stars", 0.0)), "booking effect")
				"sale":
					_check(game.state.funds == funds - effect.get("fee", 0) and game.state.discount == effect.get("discount", 0.0), "sale effect")
				_:
					_check(game.sim.ingredient_cost == ingredients + effect.get("cost", 0) and
						is_equal_approx(game.state.event_stars, float(effect.get("stars", 0.0)) + (0.03 if id == "drunk" and index == 0 else 0.0)) and game.state.messages.back().begins_with(effect.result), "live effect")
					if id == "birthday" and guest >= 0:
						_check(game.state.profiles[guest].loyalty == loyalty + effect.loyalty, "birthday loyalty effect")
		print("forced event %s: 3 choices" % id)

func _check_placement() -> void:
	var game := Campaign.new(Store.new(root_path.path_join("placement")))
	_check(not game.can_place(3, Vector2i(2, 6)) and not game.move(-1, Campaign.Layout.ENTRY) and not game.move(-1, Vector2i(-1, 0)), "locked tatami and reserved entrance")
	_check(not game.move(0, Vector2i(0, 0)), "table footprint cannot cross the boundary")
	var original: Vector2i = game.state.decor
	_check(game.move(-1, Vector2i(0, 0)), "move decoration")
	game.restore_placement(true)
	_check(game.state.decor == original, "placement undo")
	game.restore_placement(false)
	var resumed := Campaign.new(game.store)
	_check(resumed.load_slot(0) and resumed.state.decor == Vector2i(0, 0), "redo autosaved")
	game._change_stars(1.0)
	var placed := false
	for y in Campaign.Layout.SIZE.y:
		for x in Campaign.Layout.SIZE.x:
			if game.move(3, Vector2i(x, y)):
				placed = true
				break
		if placed:
			break
	_check(placed, "place unlocked tatami")
	var moved := false
	for y in Campaign.Layout.SIZE.y:
		for x in Campaign.Layout.SIZE.x:
			if game.move(0, Vector2i(x, y)):
				moved = true
				break
		if moved:
			break
	_check(moved, "move table")
	game.open_shop()
	for i in 3800:
		if game.state.stage != "service":
			break
		game.step()
	_check(game.sim.finished and game.sim.navigation.failures == 0 and game.sim.revenue > 0, "edited shop remains operational")
	print("placement: tatami=%s table_moved=%s path_failures=%d" % [placed, moved, game.sim.navigation.failures])

func _check_prices() -> void:
	var normal := Campaign.new(Store.new(root_path.path_join("base-price")))
	var raised := Campaign.new(Store.new(root_path.path_join("raised-price")))
	raised.set_price(0, 3500)
	_check(raised.active_menu()[0].price == 3500 and raised.active_menu()[0].recommended == 980, "price and recommendation")
	for game in [normal, raised]:
		game.open_shop()
		while game.state.stage == "service":
			game.step()
	_check(raised.sim.popularity.get("焼き鳥盛り", 0) < normal.sim.popularity.get("焼き鳥盛り", 0), "higher price suppresses orders")
	_check(raised.sim.satisfaction_breakdown().price < normal.sim.satisfaction_breakdown().price, "higher price reduces perceived value")
	print("price comparison: orders=%d→%d price_satisfaction=%.2f→%.2f" % [
		normal.sim.popularity.get("焼き鳥盛り", 0), raised.sim.popularity.get("焼き鳥盛り", 0),
		normal.sim.satisfaction_breakdown().price, raised.sim.satisfaction_breakdown().price])
