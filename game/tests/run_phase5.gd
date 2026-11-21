extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")
const Sim = preload("res://scripts/simulation.gd")
const Events = preload("res://data/events.gd")
const Data = preload("res://data/management.gd")
const Store = preload("res://scripts/save_store.gd")
var folder := "user://phase5-tests-%d" % OS.get_process_id()
var checks := 0
var failures := 0

func _initialize() -> void:
	_events()
	_customers()
	_staff()
	_promotions()
	_save()
	print("Phase 5: %s (%d/%d checks)" % ["PASS" if failures == 0 else "FAIL", checks - failures, checks])
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(int(failures > 0))

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + label)

func _game() -> Campaign:
	return Campaign.new(Store.new(folder))

func _mat(game: Campaign) -> void:
	game.state.stars = 3.0
	game.state.tatami = true
	_check(game.edit_furniture("tatami", -1, Vector2i(0, 1)), "tatami fixture")

func _events() -> void:
	var count := 0
	_check(Events.EVENTS.size() >= 15, "event count")
	for id in Events.EVENTS:
		var choices: Array = Events.EVENTS[id].choices
		_check(choices.size() in [2, 3], id + " options")
		for index in choices.size():
			var game := _game()
			game.state.day = 10
			if id == "banquet":
				_mat(game)
			if Events.stage_for(id) == "service":
				for person in game.state.profiles:
					person.loyalty = 40
				game.open_shop()
				while game._birthday_guest() < 0 and game.tick < 420:
					game.step()
			else:
				game.state.stage = Events.stage_for(id)
			var effect: Dictionary = choices[index]
			var funds: int = game.state.funds
			var stars: float = game.state.stars
			var ingredients := game.sim.ingredient_cost if game.sim != null else 0
			var guest := game._birthday_guest() if effect.has("loyalty") else -1
			var loyalty := int(game.state.profiles[guest].loyalty) if guest >= 0 else 0
			var label := "%s/%d" % [id, index]
			_check(game.request_event(id), label + " force event")
			var result := game.choose(index)
			_check(not result.is_empty() and game.save_error == OK and game.pending.is_empty()
				and game.state.event_days.get(id) == 10 and not game.request_event(id), label + " apply once")
			_check(game.state.funds == funds - int(effect.get("fee", 0)), label + " fee")
			if game.sim != null:
				_check(game.sim.ingredient_cost == ingredients + int(effect.get("cost", 0))
					and game.state.messages.back().begins_with(effect.result)
					and is_equal_approx(game.state.event_stars, float(effect.get("stars", 0.0)) + (0.03 if id == "drunk" and index == 0 else 0.0)), label + " live result")
			else:
				_check(result == effect.result and is_equal_approx(game.state.stars,
					clampf(stars + float(effect.get("stars", 0.0)), 1.0, 5.0)), label + " management result")
			if effect.has("loyalty"):
				_check(guest >= 0 and game.state.profiles[guest].loyalty == loyalty + effect.loyalty, label + " loyalty")
			if effect.has("discount"):
				_check(is_equal_approx(game.state.discount, effect.discount), label + " ingredient cost modifier")
			if effect.has("publicity"):
				_check(game.active_promotions(10).is_empty() and game.active_promotions(11)[0].traffic == effect.publicity
					and game.active_promotions(13).is_empty(), label + " publicity window")
			if effect.has("booking"):
				_check(game.state.booking == effect.booking, label + " booking size")
			if effect.has("tatami_booking"):
				game.leave_settlement()
				if not game.pending.is_empty():
					game.choose(0)
				_check(not game.remove_furniture("tatami", 0), "reserved tatami protected")
				game.open_shop()
				game.step()
				var party := game.sim.parties[0]
				_check(party.kind == Sim.Kind.BANQUET and party.members.size() == 4 and party.seat_group >= 0
					and game.sim.seats[party.seat_group].kind == "tatami", "reservation occupies tatami")
			if id == "sick":
				game.open_shop()
				_check(game.sim.hall.size() == index + 1 and game.state.staff.size() == 4, label + " on-duty roster")
			if effect.has("seasonal"):
				_check(game.active_menu().back().name == "初鰹のたたき", label + " daily dish")
			for key in ["opening_traffic", "opening_mood", "slow_grill"]:
				if effect.has(key):
					game.open_shop()
					_check(game.sim.opening_effects[key] == effect[key], label + " opening modifier " + key)
			count += 1
	print("Forced events=%d choices=%d" % [Events.EVENTS.size(), count])

func _run(sim: Sim) -> void:
	for tick in 3800:
		if sim.finished:
			break
		sim.step()

func _customers() -> void:
	var game := _game()
	_mat(game)
	game.state.day = 12
	game.trial(0, 1)
	game.open_shop()
	var sim := game.sim
	_run(sim)
	_check(sim.finished and sim.departed == sim.arrived, "all guests depart")
	_check(sim.party_counts.size() == 6 and sim.party_counts.min() > 0 and sim.ordered_by_kind.size() == 6, "six customer kinds arrive and order")
	var specialty := "鶏の唐揚げ"
	var tourists: Dictionary = sim.ordered_by_kind.get(Sim.Kind.TOURIST, {})
	var students: Dictionary = sim.ordered_by_kind.get(Sim.Kind.STUDENT, {})
	var tourist_share := float(tourists.get(specialty, 0)) / maxf(1, tourists.values().reduce(func(a, b): return a + b, 0))
	var student_share := float(students.get(specialty, 0)) / maxf(1, students.values().reduce(func(a, b): return a + b, 0))
	print("Customer parties=%s tourist specialty share=%.3f student specialty share=%.3f orders=%s" % [str(sim.party_counts), tourist_share, student_share, str(sim.ordered_by_kind)])
	_check(tourist_share > student_share, "tourists order the developed dish more often")
	var student := Sim.Party.new()
	student.kind = Sim.Kind.STUDENT
	_check(sim._item_weight(student, sim.menu[5]) > sim._item_weight(student, sim.menu[4]), "students favor cheaper dishes")
	student.guest_name = "小林"
	var second := Sim.Party.new()
	second.kind = student.kind
	second.guest_name = "近藤"
	for moment in 4:
		sim._speak(student, moment)
		sim._speak(second, moment)
		_check(student.bubble.begins_with("小林「") and second.bubble.begins_with("近藤「")
			and student.bubble.get_slice("「", 1) != second.bubble.get_slice("「", 1), "named dialogue and deduplication %d" % moment)

func _staff() -> void:
	var game := _game()
	_check(game.state.staff.map(func(person: Dictionary) -> String: return person["trait"]).size() == 4
		and game.jobs().all(func(person: Dictionary) -> bool: return Data.TRAITS.has(person["trait"])), "staff and candidate traits")
	game.open_shop()
	var sim := game.sim
	var worker := sim.kitchen[0]
	var normal := Sim.Worker.new()
	normal.stamina = worker.stamina
	_check(is_equal_approx(sim._task_speed(normal) / sim._task_speed(worker), 0.85), "organized reduces task time by 15 percent")
	sim.minute = Sim.CLOSE
	worker = sim.kitchen[1]
	normal.stamina = worker.stamina
	_check(is_equal_approx(1.0 - sim._pace(worker), (1.0 - sim._pace(normal)) * 0.5), "durable halves late slowdown")
	var party := Sim.Party.new()
	party.budget = 2500
	var before: float = sim.satisfaction_parts(party).service
	var hall := sim.hall[0]
	party.state = Sim.State.PAY
	party.members.append(Sim.Navigation.Walker.new(Campaign.Layout.ENTRY))
	hall.task = {"party": party, "kind": "cash", "state": Sim.State.PAY}
	sim._update_hall(hall)
	_check(is_equal_approx(sim.satisfaction_parts(party).service - before - hall.skill * 6.0, 3.0), "friendly adds three service points")
	party.state = Sim.State.EAT
	sim.parties.append(party)
	_check(game.request_event("drunk") and not game.choose(0).is_empty()
		and is_equal_approx(game.state.event_stars, 0.07) and is_equal_approx(party.mood, 5.0), "calm adds 0.03 stars and two mood points")

func _promotions() -> void:
	var controls: Array[Sim] = []
	var seeds := [721, 137, 902, 1741, 5831]
	for seed in seeds:
		var control := _game()
		control.state.seed = seed
		control.state.day = 2
		control.open_shop()
		_run(control.sim)
		controls.append(control.sim)
	for id in Data.PROMOTIONS:
		var offer: Dictionary = Data.PROMOTIONS[id]
		var before := Vector3i.ZERO
		var after := Vector3i.ZERO
		for i in seeds.size():
			var game := _game()
			game.state.seed = seeds[i]
			_check(game.promote(id) and game.state.funds == Sim.INITIAL_FUNDS - offer.fee, id + " purchase")
			_check(game.active_promotions(1).is_empty() and game.active_promotions(offer.days + 1).size() == 1
				and game.active_promotions(offer.days + 2).is_empty(), id + " start and expiry")
			game.state.day = 2
			game.open_shop()
			_run(game.sim)
			var control := controls[i]
			before += Vector3i(control.arrived, control.parties.size(), control.party_counts[offer.kind])
			after += Vector3i(game.sim.arrived, game.sim.parties.size(), game.sim.party_counts[offer.kind])
		print("Promotion %s (5 seeds): guests %d -> %d, parties %d -> %d, target parties %d -> %d" %
			[id, before.x, after.x, before.y, after.y, before.z, after.z])
		_check(after.x > before.x and after.y > before.y, id + " more visits")
		_check(float(after.z) / after.y > float(before.z) / before.y, id + " target mix")
	var game := _game()
	_check(game.promote("coupon") and game.promote("coupon") and not game.promote("sns"), "two overlapping offers, including same offer")

func _save() -> void:
	var game := _game()
	game.state.day = 10
	_check(game.request_event("seasonal") and not game.choose(0).is_empty(), "create cooldown")
	_check(game.promote("sns"), "save active promotion")
	var restored := _game()
	_check(restored.load_slot(0) and restored.state.event_days == game.state.event_days
		and restored.state.staff == game.state.staff and restored.state.promotions == game.state.promotions, "cooldown, traits and promotions persist")
	restored.state.day += 1
	restored.state.handled.clear()
	_check(not restored.request_event("seasonal"), "cooldown blocks the next day")
	restored.state.day += 4
	_check(restored.request_event("seasonal"), "cooldown expires")
	game.open_shop()
	for i in 350:
		game.step()
	_check(game.request_event("drunk") and not game.choose(0).is_empty() and restored.load_slot(0)
		and restored.sim.random.state == game.sim.random.state and restored.sim.ingredient_cost == game.sim.ingredient_cost
		and restored.sim.recent_lines == game.sim.recent_lines, "live replay restores effects, dialogue and RNG")
