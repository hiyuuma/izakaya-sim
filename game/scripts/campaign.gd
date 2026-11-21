extends RefCounted

const Simulation = preload("res://scripts/simulation.gd")
const Layout = preload("res://data/layout.gd")
const Placement = preload("res://scripts/placement.gd")
const Events = preload("res://data/events.gd")
const Store = preload("res://scripts/save_store.gd")
const Management = preload("res://data/management.gd")
const DAYS := 30
const INTERIM_DAY := 7
const RENT := 120000
const BANKRUPTCY := -200000
const HOURS := 7
const FIXED_COST := 3500
const REGULAR_LEVEL := 20
const REPUTATION_BASELINE := 35.0
const REPUTATION_RATE := 0.012
const POST_INTERIM_REPUTATION_RATE := 0.004

const LIVE := {
	2: {"tick": 1120, "id": "drunk"},
	3: {"tick": 1120, "id": "blog"},
	5: {"tick": 125, "id": "birthday"},
}

var store: Store
var state: Dictionary
var catalog: Array
var sim: Simulation
var pending := ""
var tick := 0
var save_error := OK
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []

func _init(save_store: Store = null, seed_value: int = 721) -> void:
	store = save_store if save_store != null else Store.new()
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/menu.json"))
	catalog.append_array(JSON.parse_string(FileAccess.get_file_as_string("res://data/unlocks.json")))
	catalog.append_array(Management.recipes())
	state = {
		"seed": seed_value, "day": 1, "stage": "management", "funds": Simulation.INITIAL_FUNDS,
		"stars": 1.0, "tatami": false, "prices": {}, "tables": Layout.TABLES.duplicate(), "decor": Vector2i(1, 7),
		"profiles": [
			{"name": "佐藤 直樹", "kind": 0, "count": 1, "favorite": "焼き鳥盛り", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "田中 美咲", "kind": 2, "count": 2, "favorite": "梅サワー", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "伊藤 健太", "kind": 1, "count": 3, "favorite": "つくね", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "山本 遥", "kind": 0, "count": 1, "favorite": "日本酒", "seat": -1, "visits": 0, "loyalty": 0}
		],
		"booking": 0, "discount": 0.0, "history": [], "handled": [], "replay": [],
		"event_stars": 0.0, "messages": [], "management_cost": 0, "notice": "", "opening_profiles": []
	}
	_upgrade_state()
	for index in 10:
		state.prices[index] = int(catalog[index].price)

func _upgrade_state() -> void:
	if state.has("staff"):
		return
	state.merge({"staff": Management.STARTERS.duplicate(true), "trial_day": 0, "trials": {},
		"pairings": {}, "month": {}, "counters": Layout.COUNTER.duplicate(), "tatamis": [],
		"decorations": [], "equipment": {}, "shared_prep": false, "opening_stars": state.stars})
	Management.extend_profiles(state.profiles)
	if state.tables.size() > 3:
		state.tatamis.append({"cell": state.tables.pop_back(), "legacy": true})
	var original_groups := Layout.seat_groups(state.tables, layout_options())
	for guest in state.profiles:
		if guest.seat in range(original_groups.size()):
			guest.seat_cell = original_groups[guest.seat].cell
			guest.seat_kind = original_groups[guest.seat].kind
	if not Placement.valid(state.tables, state.decor, layout_options()):
		state.shared_prep = true

func total_sales() -> int:
	var sales := 0
	for record in state.history:
		sales += int(record.sales)
	return sales

func _can_spend(cost: int) -> bool:
	return state.stage == "management" and pending.is_empty() and state.funds >= cost

func _spend(cost: int) -> void:
	state.funds -= cost
	state.management_cost += cost

func trial(ingredient: int, method: int) -> Dictionary:
	if ingredient not in range(Management.INGREDIENTS.size()) or method not in range(Management.METHODS.size()):
		return {"status": "invalid"}
	var key := ingredient * Management.METHODS.size() + method
	if state.trials.has(key):
		return state.trials[key].duplicate()
	if not _can_spend(Management.TRIAL_COST) or state.trial_day == state.day:
		return {"status": "unavailable"}
	_spend(Management.TRIAL_COST)
	state.trial_day = state.day
	var result := {"status": "hint", "text": ""}
	for index in range(20, catalog.size()):
		var dish: Dictionary = catalog[index]
		if dish.trial == key:
			state.prices[index] = int(dish.price)
			result = {"status": "discovered", "text": "%sをメニューに加えました。" % dish.name, "name": dish.name}
			break
	if result.status == "hint":
		for offset in range(1, Management.METHODS.size()):
			var alternate := (method + offset) % Management.METHODS.size()
			if not Management.RECIPES[ingredient][alternate].is_empty():
				result.text = Management.HINTS[alternate]
				break
	state.trials[key] = result
	state.notice = result.text
	save(0)
	return result.duplicate()

func jobs() -> Array:
	return Management.jobs(state.day, state.stars, total_sales()).filter(
		func(candidate: Dictionary) -> bool: return _staff_index(candidate.id) < 0 and candidate.id not in state.get("hired_today", []))

func _staff_index(id: int) -> int:
	return state.staff.find_custom(func(worker: Dictionary) -> bool: return worker.id == id)

func hire(id: int) -> bool:
	if state.staff.size() >= Management.STAFF_LIMIT:
		return false
	for candidate in jobs():
		if candidate.id == id and _can_spend(candidate.fee):
			_spend(candidate.fee)
			state.staff.append(candidate)
			if not state.has("hired_today"):
				state.hired_today = []
			state.hired_today.append(id)
			save(0)
			return true
	return false

func dismiss(id: int) -> bool:
	var index := _staff_index(id)
	if state.stage != "management" or not pending.is_empty() or index < 0:
		return false
	var role: String = state.staff[index].role
	if state.staff.filter(func(worker: Dictionary) -> bool: return worker.role == role).size() <= 1:
		return false
	state.staff.remove_at(index)
	save(0)
	return true

func train(id: int) -> bool:
	var index := _staff_index(id)
	if index < 0 or not _can_spend(Management.TRAINING_COST):
		return false
	var worker: Dictionary = state.staff[index]
	if worker.get("trained_day", 0) == state.day:
		return false
	_spend(Management.TRAINING_COST)
	worker.xp += 12
	worker.trained_day = state.day
	save(0)
	return true

func layout_options() -> Dictionary:
	return {"counters": state.counters, "tatamis": state.tatamis, "decorations": state.decorations,
		"shared_prep": state.get("shared_prep", false)}

func _layout_change(kind: String, index: int, cell: Vector2i, id: int) -> Dictionary:
	var placement := _placement_snapshot()
	var key: String = {"counter": "counters", "table": "tables", "tatami": "tatamis", "decor": "decorations"}.get(kind, "")
	if key.is_empty():
		return {}
	var items: Array = placement[key]
	if index < -1 or index >= items.size():
		return {}
	if index == -1:
		if kind == "decor" and id not in range(Management.DECOR.size()):
			return {}
		match kind:
			"decor": items.append({"cell": cell, "id": id})
			"tatami": items.append({"cell": cell})
			_: items.append(cell)
	elif kind in ["decor", "tatami"]:
		items[index].cell = cell
	else:
		items[index] = cell
	return placement

func furniture_cost(kind: String, id: int = 0) -> int:
	return int(Management.DECOR[id][1]) if kind == "decor" else int(Management.SEATS[kind][1])

func furniture_unlocked(kind: String, id: int = 0) -> bool:
	return state.stars >= float(Management.DECOR[id][3] if kind == "decor" else Management.SEATS[kind][2]) or (kind == "tatami" and state.tatami)

func can_edit_furniture(kind: String, index: int, cell: Vector2i, id: int = 0) -> bool:
	var placement := _layout_change(kind, index, cell, id)
	if placement.is_empty() or state.stage != "management" or not pending.is_empty():
		return false
	if index == -1 and (not furniture_unlocked(kind, id) or not _can_spend(furniture_cost(kind, id))):
		return false
	return Placement.valid(placement.tables, placement.decor, placement)

func edit_furniture(kind: String, index: int, cell: Vector2i, id: int = 0) -> bool:
	if not can_edit_furniture(kind, index, cell, id):
		return false
	var placement := _layout_change(kind, index, cell, id)
	if placement == _placement_snapshot():
		return false
	_begin_placement()
	_apply_placement(placement)
	if index == -1:
		var cost := furniture_cost(kind, id)
		_spend(cost)
		undo_stack.back().delta = cost
	save(0)
	return true

func remove_furniture(kind: String, index: int) -> bool:
	if state.stage != "management" or not pending.is_empty():
		return false
	var key: String = {"counter": "counters", "table": "tables", "tatami": "tatamis", "decor": "decorations"}.get(kind, "")
	if key.is_empty() or index not in range(state[key].size()):
		return false
	# Keep at least one seat group for parties.
	if kind != "decor" and state.counters.size() + state.tables.size() + state.tatamis.size() <= 1:
		return false
	_begin_placement()
	state[key].remove_at(index)
	save(0)
	return true

func can_upgrade(station: String) -> bool:
	if not Management.UPGRADES.has(station) or state.equipment.has(station):
		return false
	var offer: Array = Management.UPGRADES[station]
	return _can_spend(offer[1]) and state.stars >= float(offer[2]) and total_sales() >= int(offer[3])

func upgrade(station: String) -> bool:
	if not can_upgrade(station):
		return false
	_spend(Management.UPGRADES[station][1])
	state.equipment[station] = 2
	save(0)
	return true

func purchase(index: int) -> bool:
	if not can_purchase(index):
		return false
	_spend(int(catalog[index].fee))
	state.prices[index] = int(catalog[index].price)
	return true

func can_purchase(index: int) -> bool:
	if index < 10 or index >= 20 or state.prices.has(index):
		return false
	var dish: Dictionary = catalog[index]
	return _can_spend(int(dish.fee)) and state.stars + 0.00001 >= float(dish.stars)

func set_price(index: int, price: int) -> void:
	if state.stage == "management" and state.prices.has(index):
		state.prices[index] = clampi(price, 100, 9999)

func active_menu() -> Array:
	var items := []
	for index in catalog.size():
		if state.prices.has(index):
			var item: Dictionary = catalog[index].duplicate()
			item.recommended = item.price
			item.price = state.prices[index]
			items.append(item)
	return items

func can_place(index: int, cell: Vector2i) -> bool:
	if index == -1:
		return Rect2i(Vector2i.ZERO, Layout.SIZE).has_point(cell) and Placement.valid(state.tables, cell, layout_options())
	if index in range(state.tables.size()):
		return can_edit_furniture("table", index, cell)
	if index == 3 and state.tables.size() == 3 and state.tatamis.is_empty():
		return can_edit_furniture("tatami", -1, cell)
	return false

func move(index: int, cell: Vector2i) -> bool:
	if state.stage != "management" or not pending.is_empty() or not can_place(index, cell):
		return false
	if index >= 0:
		return edit_furniture("table", index, cell) if index < state.tables.size() else edit_furniture("tatami", -1, cell)
	if state.decor == cell:
		return false
	_begin_placement()
	state.decor = cell
	save(0)
	return true

func _placement_snapshot() -> Dictionary:
	var result := layout_options().duplicate(true)
	result.merge({"tables": state.tables.duplicate(), "decor": state.decor})
	return result

func _begin_placement() -> void:
	undo_stack.append({"layout": _placement_snapshot(), "delta": 0})
	redo_stack.clear()

func _apply_placement(placement: Dictionary) -> void:
	for key in placement:
		state[key] = placement[key]

func restore_placement(undo: bool) -> void:
	var source := undo_stack if undo else redo_stack
	var destination := redo_stack if undo else undo_stack
	if state.stage != "management" or not pending.is_empty() or source.is_empty():
		return
	var entry: Dictionary = source.back()
	var delta := int(entry.delta)
	if delta < 0 and state.funds < -delta:
		return
	source.pop_back()
	destination.append({"layout": _placement_snapshot(), "delta": -delta})
	_apply_placement(entry.layout)
	_spend(-delta)
	save(0)

func _new_sim() -> Simulation:
	var options := {
		"menu": active_menu(), "tables": state.tables, "decor": state.decor,
		"profiles": state.opening_profiles.duplicate(true), "booking": state.booking,
		"discount": state.discount, "stars": state.opening_stars,
	}
	if not state.get("legacy_service", false):
		options.merge({"layout": layout_options(), "staff": state.staff, "equipment": state.equipment,
			"day": state.day, "pairings": state.pairings})
	else:
		options.tables = state.tables + state.tatamis.map(func(item: Dictionary) -> Vector2i: return item.cell)
	return Simulation.new(state.seed + (state.day - 1) * 137, options)

func open_shop() -> void:
	if state.stage != "management" or pending != "":
		return
	state.opening_profiles = state.profiles.duplicate(true)
	state.opening_stars = state.stars
	sim = _new_sim()
	state.stage = "service"
	tick = 0
	undo_stack.clear()
	redo_stack.clear()

func step() -> void:
	if state.stage != "service" or pending != "":
		return
	sim.step()
	tick += 1
	if sim.finished:
		_settle()
		return
	var scheduled: Dictionary = LIVE.get(state.day, {})
	if tick >= scheduled.get("tick", 999999) and scheduled.get("id", "") not in state.handled:
		request_event(scheduled.id)

func request_event(id: String) -> bool:
	if not Events.EVENTS.has(id) or id in state.handled or pending != "":
		return false
	var stage: String = {"booking": "settlement", "sale": "management"}.get(id, "service")
	if state.stage != stage or (id == "birthday" and _birthday_guest() < 0):
		return false
	pending = id
	return true

func _birthday_guest() -> int:
	for party in sim.parties:
		if party.regular >= 0 and party.state in [Simulation.State.ORDER, Simulation.State.FOOD, Simulation.State.EAT]:
			if state.profiles[party.regular].loyalty >= REGULAR_LEVEL:
				return party.regular
	return -1

func choose(index: int) -> String:
	if pending == "":
		return ""
	var id := pending
	var choices: Array = Events.EVENTS[id].choices
	if index < 0 or index >= choices.size():
		return ""
	var effect: Dictionary = choices[index]
	if int(effect.get("fee", 0)) > 0 and state.funds < int(effect.fee):
		return ""
	pending = ""
	state.handled.append(id)
	if state.stage == "service":
		sim.apply_live_choice(id, index, effect)
		state.replay.append({"tick": tick, "id": id, "choice": index})
		state.event_stars += float(effect.get("stars", 0.0))
		if id == "birthday":
			var guest := _birthday_guest()
			if guest >= 0:
				state.profiles[guest].loyalty = mini(100, state.profiles[guest].loyalty + int(effect.loyalty))
		state.messages.append(effect.result)
	elif id == "booking":
		state.booking = int(effect.get("booking", 0))
		_change_stars(float(effect.get("stars", 0.0)))
	else:
		state.discount = float(effect.get("discount", 0.0))
		state.funds -= int(effect.get("fee", 0))
		state.management_cost += int(effect.get("fee", 0))
	state.notice = "記事の掲載結果は閉店後に確認できます。" if id == "blog" else effect.result
	save(0)
	return state.notice

func _change_stars(delta: float) -> void:
	state.stars = snappedf(clampf(state.stars + delta, 1.0, 5.0), 0.0001)
	state.tatami = state.tatami or state.stars >= 2.0

func _settle() -> void:
	var regulars := []
	for party in sim.parties:
		if party.regular < 0 or not party.paid:
			continue
		var guest: Dictionary = state.profiles[party.regular]
		var was_regular: bool = guest.loyalty >= REGULAR_LEVEL
		guest.visits += 1
		if party.visited_seat >= 0 and (guest.seat < 0 or (sim.expanded and party.preferred_seat < 0)):
			guest.seat = party.visited_seat
			guest.seat_cell = sim.seats[party.visited_seat].cell
			guest.seat_kind = sim.seats[party.visited_seat].kind
		for dish in party.tasted:
			if sim._satisfaction(party) >= 55.0 and (guest.favorite_trial.is_empty() or guest.visits % 3 == 0):
				guest.favorite = dish
				guest.favorite_trial = dish
				break
		guest.loyalty = mini(100, guest.loyalty + maxi(0, roundi((sim._satisfaction(party) - 38.0) / 2.6)))
		if not was_regular and guest.loyalty >= REGULAR_LEVEL:
			regulars.append(guest.name)
	var wages := 0
	for worker in state.staff:
		wages += int(worker.wage) * HOURS
		worker.xp += 2
	state.erase("legacy_service")
	state.pairings.merge(sim.discovered_pairings, true)
	var net := sim.revenue - sim.ingredient_cost - wages - FIXED_COST
	state.funds += net
	var satisfaction := sim.average_satisfaction()
	var rate := REPUTATION_RATE if state.day <= INTERIM_DAY else POST_INTERIM_REPUTATION_RATE
	_change_stars((satisfaction - REPUTATION_BASELINE) * rate + float(state.event_stars))
	var popular := sim.popularity.keys()
	popular.sort_custom(func(a: String, b: String) -> bool:
		return sim.popularity[a] > sim.popularity[b] if sim.popularity[a] != sim.popularity[b] else a < b)
	var top := []
	for name in popular.slice(0, 3):
		top.append({"name": name, "count": sim.popularity[name]})
	state.history.append({
		"sales": sim.revenue, "ingredients": sim.ingredient_cost, "wages": wages, "fixed": FIXED_COST,
		"net": net, "funds": state.funds, "satisfaction": satisfaction, "breakdown": sim.satisfaction_breakdown(),
		"arrived": sim.arrived, "paid": sim.paid_guests, "top": top, "regulars": regulars,
		"stars": state.stars, "events": state.messages.duplicate(), "hourly": sim.sales_by_hour.duplicate(),
	})
	state.opening_profiles = []
	state.booking = 0
	state.discount = 0.0
	state.stage = "settlement"
	state.notice = ""
	if state.day == DAYS:
		_close_month()
		state.history.back().funds = state.funds
	if state.funds <= BANKRUPTCY:
		state.stage = "bankrupt"
		state.notice = "資金が−20万円に達したため、閉店しました。"
	elif state.funds < 0:
		state.notice = "資金がマイナスです。営業を続けて収支を立て直せます。"
	if state.day == 1 and state.stage == "settlement":
		request_event("booking")
	save(0)

func _close_month() -> void:
	var operating := 0
	var reputation := []
	for record in state.history:
		operating += int(record.net)
		reputation.append(record.stars)
	state.funds -= RENT
	state.month = {"rent": RENT, "sales": total_sales(), "operating": operating,
		"management": state.management_cost, "net": operating - int(state.management_cost) - RENT,
		"stars": reputation}

func show_interim() -> void:
	if state.stage == "settlement" and state.day == INTERIM_DAY:
		state.stage = "interim"
		save(0)

func leave_settlement() -> void:
	if state.stage not in ["settlement", "interim"] or pending != "":
		return
	if state.day == DAYS:
		state.stage = "complete"
		save(0)
		return
	state.day += 1
	state.stage = "management"
	state.handled = []
	state.erase("hired_today")
	state.replay = []
	state.messages = []
	state.event_stars = 0.0
	state.notice = ""
	sim = null
	tick = 0
	if state.day == 4:
		request_event("sale")

func save(slot: int) -> Error:
	save_error = store.write_slot(slot, {"game": state, "tick": tick, "pending": pending})
	return save_error

func load_slot(slot: int) -> bool:
	var snapshot := store.load_slot(slot)
	if snapshot.is_empty():
		return false
	state = snapshot.game
	var legacy := not state.has("staff")
	_upgrade_state()
	if legacy and state.stage == "service":
		state.legacy_service = true
	if legacy and state.stage == "complete" and state.day == INTERIM_DAY:
		state.stage = "interim"
	tick = snapshot.tick
	pending = snapshot.pending
	undo_stack.clear()
	redo_stack.clear()
	sim = null
	if state.stage == "service":
		sim = _new_sim()
		var clock := 0
		for decision in state.replay:
			while clock < decision.tick:
				sim.step()
				clock += 1
			sim.apply_live_choice(decision.id, decision.choice, Events.EVENTS[decision.id].choices[decision.choice])
		while clock < tick:
			sim.step()
			clock += 1
	return true
