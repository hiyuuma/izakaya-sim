extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")
const Data = preload("res://data/management.gd")
const Sim = preload("res://scripts/simulation.gd")
const Store = preload("res://scripts/save_store.gd")
var folder := "user://phase4-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var checks := 0

func _initialize() -> void:
	_trials()
	_pairings()
	_staff_and_layout()
	_recovery()
	_legacy()
	var standard := _month(true)
	var passive := _month(false)
	_check(standard.sales > passive.sales, "expansion improves sales on the same seed")
	print("Phase 4: %s (%d/%d checks)" % ["PASS" if failures == 0 else "FAIL", checks - failures, checks])
	for subfolder in DirAccess.get_directories_at(folder):
		var path := folder.path_join(subfolder)
		for file in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	quit(int(failures > 0))

func _game(name: String) -> Campaign:
	return Campaign.new(Store.new(folder.path_join(name)))

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + label)

func _trials() -> void:
	var game := _game("trials")
	var recipes := 0
	var hints := 0
	for ingredient in Data.INGREDIENTS.size():
		for method in Data.METHODS.size():
			var balance: int = game.state.funds
			var result := game.trial(ingredient, method)
			var recipe: String = Data.RECIPES[ingredient][method]
			if recipe.is_empty():
				hints += 1
				_check(result.status == "hint" and not result.text.is_empty(), "hint %d/%d" % [ingredient, method])
			else:
				recipes += 1
				_check(result.status == "discovered" and result.name == recipe, "recipe %d/%d" % [ingredient, method])
			_check(game.trial(ingredient, method) == result and game.state.funds == balance - Data.TRIAL_COST, "trial charged once")
			if ingredient == 0 and method == 0:
				_check(game.trial(0, 1).status == "unavailable", "only one trial per management phase")
			game.state.day += 1
	_check(game.trial(-1, 0).status == "invalid" and game.trial(0, 8).status == "invalid", "trial bounds")
	game._change_stars(4.0)
	for index in range(10, 20):
		game.purchase(index)
	_check(recipes == 20 and hints == 20 and game.active_menu().size() == 40 and game.catalog.size() == 40, "forty-item cap")
	_check(not game.can_purchase(20), "developed menus are outside the purchase catalog")
	print("trials: combinations=40 discoveries=%d hints=%d menu=%d" % [recipes, hints, game.active_menu().size()])

func _pairings() -> void:
	var game := _game("pairs")
	game.state.pairings["焼き鳥盛り"] = "生ビール"
	game.open_shop()
	var party := Sim.Party.new()
	party.budget = 3000
	var baseline := game.sim._satisfaction(party)
	game.sim._apply_pairing(party, {"焼き鳥盛り": 1, "日本酒": 1})
	_check(is_equal_approx(game.sim._satisfaction(party), baseline), "mismatched dishes do not grant a bonus")
	game.sim._apply_pairing(party, {"焼き鳥盛り": 1, "生ビール": 1})
	_check(is_equal_approx(game.sim._satisfaction(party), baseline + 7.0), "known pairing still boosts satisfaction")
	_check(not party.pairing.is_empty() and game.sim.discovered_pairings.is_empty(), "known pairing still provides a reaction")
	game.sim._apply_pairing(party, {"つくね": 1, "ハイボール": 1})
	_check(game.sim.discovered_pairings.get("つくね") == "ハイボール", "new pairing is discovered")

func _play_day(game: Campaign) -> bool:
	if not game.pending.is_empty():
		game.choose(0)
	game.open_shop()
	for tick in 3800:
		if game.state.stage != "service":
			break
		if not game.pending.is_empty():
			game.choose(0)
		game.step()
	return game.sim != null and game.sim.finished

func _staff_and_layout() -> void:
	var game := _game("staff")
	var candidate: Dictionary = game.jobs()[2]
	_check(game.jobs().size() == 4 and game.hire(candidate.id), "four candidates and hire prep specialist")
	_check(game.train(candidate.id) and not game.train(candidate.id), "training costs money once per day")
	game.trial(0, 1)
	_check(_play_day(game), "shop with fifth worker closes")
	_check(game.sim.kitchen.size() == 3 and game.sim.kitchen.back().station == "prep", "hired staff works in the kitchen")
	_check(game.state.history.back().wages == 33250 + candidate.wage * 7, "hired staff is paid")
	_check(game.state.staff.back().xp == 14, "training and operating experience both apply")
	var loaded := Campaign.new(game.store)
	_check(loaded.load_slot(0) and loaded.state == game.state and not game.state.pairings.is_empty(),
		"trials, menu, pairings and staff persist")
	game.choose(2)
	game.leave_settlement()
	_check(game.jobs().size() == 4 and game.jobs()[0].id != candidate.id, "new hiring slate next day")
	for recruit in game.jobs().slice(0, 3):
		_check(game.hire(recruit.id), "hire within staff cap")
	_check(not game.hire(game.jobs()[0].id) and game.state.staff.size() == 8, "eight-person cap")
	_check(game.dismiss(candidate.id), "dismiss a worker")
	var before: int = game.state.funds
	_check(game.edit_furniture("counter", -1, Vector2i(0, 0)), "buy, place and autosave a counter")
	var counter_cost := game.furniture_cost("counter")
	game.trial(4, 2)
	game.restore_placement(true)
	_check(game.state.funds == before - Data.TRIAL_COST and game.state.counters.size() == 6, "undo refunds furniture only")
	game.restore_placement(false)
	_check(game.state.funds == before - Data.TRIAL_COST - counter_cost and game.state.counters.size() == 7, "redo charges furniture only")
	_check(game.remove_furniture("counter", 6), "remove a counter")
	_check(game.edit_furniture("table", -1, Vector2i(11, 3)), "buy a fourth table")
	_check(game.remove_furniture("table", 3), "remove purchased table")
	_check(game.remove_furniture("counter", 5), "remove an original counter")
	game.restore_placement(true)
	_check(not game.edit_furniture("decor", -1, Campaign.Layout.ENTRY, 0), "placement rejects entrance")
	_check(game.edit_furniture("decor", -1, Vector2i(0, 0), 0), "buy decoration")
	game._change_stars(4.0)
	_check(game.edit_furniture("tatami", -1, Vector2i(0, 1)), "buy tatami on open wall")
	_check(game.upgrade("drinks") and not game.upgrade("drinks"), "equipment upgrade after meeting sales requirement")
	_check(loaded.load_slot(0) and loaded.state == game.state, "layout and equipment autosave")
	game.remove_furniture("tatami", 0)
	_check(game.state.tatamis.is_empty(), "remove tatami")
	game.restore_placement(true)
	_check(game.state.tatamis.size() == 1, "undo restores tatami")

func _recovery() -> void:
	var game := _game("recovery")
	game.state.funds = -120000
	_check(_play_day(game) and game.state.stage == "settlement" and game.state.funds < 0 and "マイナス" in game.state.notice,
		"negative balance warns and leaves time to recover")
	_check(not game.choose(2).is_empty(), "free event choice works while overdrawn")
	game.leave_settlement()
	_check(game.state.stage == "management" and game.state.day == 2, "overdrawn shop opens another day")
	game.pending = ""
	game.state.funds = -260000
	_check(_play_day(game) and game.state.funds <= Campaign.BANKRUPTCY and game.state.stage == "bankrupt", "bankruptcy threshold")
	game.leave_settlement()
	_check(game.state.stage == "bankrupt", "bankruptcy ends the campaign")

func _legacy() -> void:
	var game := _game("legacy")
	# Build a version-1 Phase 3 payload with a completed week and a legacy tatami footprint.
	game.state.day = 7
	game.state.stage = "complete"
	game.state.tables.append(Vector2i(11, 3))
	game.state.decor = Vector2i(0, 0)
	for key in ["staff", "trial_day", "trials", "pairings", "month", "counters", "tatamis", "decorations", "equipment", "opening_stars", "shared_prep"]:
		game.state.erase(key)
	game.state.profiles.resize(4)
	game.save(1)
	var loaded := Campaign.new(game.store)
	_check(loaded.load_slot(1) and loaded.state.stage == "interim" and loaded.state.profiles.size() == 12
		and loaded.state.tatamis[0].cell == Vector2i(11, 3), "Phase 3 completion migrates to interim")
	loaded.leave_settlement()
	_check(loaded.state.day == 8 and _play_day(loaded) and loaded.sim.navigation.failures == 0, "legacy layout can trade on day eight")
	# Launch the Phase 3 simulation path to construct an in-service save.
	game.state.stage = "service"
	game.state.day = 2
	game.state.opening_profiles = game.state.profiles.duplicate(true)
	game.sim = Sim.new(game.state.seed + 137, {"menu": game.active_menu(), "tables": game.state.tables,
		"decor": game.state.decor, "profiles": game.state.opening_profiles, "booking": 0, "discount": 0.0, "stars": 1.0})
	for tick in 645:
		game.sim.step()
	game.tick = 645
	game.save(2)
	_check(loaded.load_slot(2) and loaded.sim.random.state == game.sim.random.state and loaded.sim.revenue == game.sim.revenue
		and loaded.sim.ingredient_cost == game.sim.ingredient_cost, "live Phase 3 save replays with the original simulation")

func _month(expand: bool) -> Dictionary:
	var name := "standard" if expand else "passive"
	var game := _game(name)
	var ledger := 500000
	var operating := 0
	var sales := 0
	var arrived := 0
	var moves := 0
	var path_failures := 0
	for day in range(1, Campaign.DAYS + 1):
		if not game.pending.is_empty():
			ledger -= int(Campaign.Events.EVENTS[game.pending].choices[0].get("fee", 0))
			game.choose(0)
		if expand:
			for index in range(10, 20):
				if game.purchase(index):
					ledger -= int(game.catalog[index].fee)
			if day in [2, 4, 6, 9, 13, 17, 21, 25]:
				var recipes := [[0, 1], [2, 2], [1, 4], [5, 2], [6, 3], [3, 1], [4, 2], [7, 4]]
				var recipe: Array = recipes[[2, 4, 6, 9, 13, 17, 21, 25].find(day)]
				game.trial(recipe[0], recipe[1])
				ledger -= Data.TRIAL_COST
			if day in [2, 5]:
				var candidate: Dictionary = game.jobs()[2 if day == 2 else 0]
				if game.hire(candidate.id):
					ledger -= int(candidate.fee)
			for station in Data.UPGRADES:
				if game.upgrade(station):
					ledger -= int(Data.UPGRADES[station][1])
			if day == 6 and game.edit_furniture("tatami", -1, Vector2i(0, 1)):
				ledger -= game.furniture_cost("tatami")
			if day == 10 and game.edit_furniture("decor", -1, Vector2i(0, 0), 2):
				ledger -= game.furniture_cost("decor", 2)
		var wages := 0
		for worker in game.state.staff:
			wages += int(worker.wage) * 7
		_check(game.state.funds == ledger, "%s day %d opening ledger" % [name, day])
		_check(_play_day(game), "%s day %d ends" % [name, day])
		var sim := game.sim
		var record: Dictionary = game.state.history.back()
		var net := sim.revenue - sim.ingredient_cost - wages - 3500
		ledger += net
		if day == Campaign.DAYS:
			ledger -= Campaign.RENT
		operating += net
		sales += sim.revenue
		arrived += sim.arrived
		moves += sim.navigation.moves
		path_failures += sim.navigation.failures
		_check(sim.arrived == sim.departed and float(sim.navigation.failures) / maxi(1, sim.navigation.moves) < 0.01,
			"%s day %d all departures and path rate" % [name, day])
		_check(record.net == net and record.wages == wages and record.funds == ledger and game.state.funds == ledger,
			"%s day %d finance" % [name, day])
		_check(game.state.stage == "settlement" and game.state.funds > Campaign.BANKRUPTCY, "%s day %d solvent" % [name, day])
		print("%s day=%d sales=%d cost=%d wages=%d net=%d cash=%d guests=%d/%d moves=%d failures=%d satisfaction=%.2f stars=%.4f" %
			[name, day, sim.revenue, sim.ingredient_cost, wages, net, ledger, sim.departed, sim.arrived,
			sim.navigation.moves, sim.navigation.failures, record.satisfaction, game.state.stars])
		if not game.pending.is_empty():
			game.choose(0)
		game.leave_settlement()
	var month: Dictionary = game.state.month
	_check(game.state.stage == "complete" and game.state.history.size() == 30 and game.state.stars >= 3.0, name + " completed at three stars or above")
	_check(month.stars.size() == 30 and month.sales == sales and month.operating == operating and month.rent == Campaign.RENT
		and month.net == ledger - 500000, name + " monthly statement reconciles")
	var named_guests: Array = game.state.profiles.filter(func(guest: Dictionary) -> bool: return guest.visits > 0)
	var changed_favorites: Array = game.state.profiles.filter(func(guest: Dictionary) -> bool: return not guest.favorite_trial.is_empty())
	_check(named_guests.size() >= 12 and (not expand or changed_favorites.size() > 0), name + " named visits and changing favorites")
	if expand:
		_check(game.state.staff.size() == 6 and game.state.equipment.size() == 3 and game.state.tatamis.size() == 1
			and game.state.decorations.size() == 1 and game.state.trials.size() == 8, "standard campaign actually expands")
	print("%s total: sales=%d month_net=%d cash=%d stars=%.4f guests=%d moves=%d failures=%d pairs=%d changed_favorites=%d" %
		[name, sales, month.net, ledger, game.state.stars, arrived, moves, path_failures, game.state.pairings.size(), changed_favorites.size()])
	return month
