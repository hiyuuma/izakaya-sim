extends RefCounted

const Simulation = preload("res://scripts/simulation.gd")
const Layout = preload("res://data/layout.gd")
const Placement = preload("res://scripts/placement.gd")
const Events = preload("res://data/events.gd")
const Store = preload("res://scripts/save_store.gd")
const DAYS := 7
const HOURS := 7
const WAGES := [1150, 1100, 1300, 1200]
const FIXED_COST := 3500
const REGULAR_LEVEL := 20
const REPUTATION_BASELINE := 35.0
const REPUTATION_RATE := 0.012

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
	state = {
		"seed": seed_value, "day": 1, "stage": "management", "funds": Simulation.INITIAL_FUNDS,
		"stars": 1.0, "tatami": false, "prices": {}, "tables": Array(Layout.TABLES), "decor": Vector2i(1, 7),
		"profiles": [
			{"name": "佐藤 直樹", "kind": 0, "count": 1, "favorite": "焼き鳥盛り", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "田中 美咲", "kind": 2, "count": 2, "favorite": "梅サワー", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "伊藤 健太", "kind": 1, "count": 3, "favorite": "つくね", "seat": -1, "visits": 0, "loyalty": 0},
			{"name": "山本 遥", "kind": 0, "count": 1, "favorite": "日本酒", "seat": -1, "visits": 0, "loyalty": 0}
		],
		"booking": 0, "discount": 0.0, "history": [], "handled": [], "replay": [],
		"event_stars": 0.0, "messages": [], "management_cost": 0, "notice": "", "opening_profiles": []
	}
	for index in 10:
		state.prices[index] = int(catalog[index].price)

func purchase(index: int) -> bool:
	if state.stage != "management" or not can_purchase(index):
		return false
	state.funds -= int(catalog[index].fee)
	state.management_cost += int(catalog[index].fee)
	state.prices[index] = int(catalog[index].price)
	return true

func can_purchase(index: int) -> bool:
	if index < 10 or index >= catalog.size() or state.prices.has(index):
		return false
	var dish: Dictionary = catalog[index]
	return state.funds >= int(dish.fee) and state.stars + 0.00001 >= float(dish.stars)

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
	return index >= -1 and (index < state.tables.size() or (index == 3 and state.tatami)) 		and Placement.can_place(state.tables, state.decor, index, cell)

func move(index: int, cell: Vector2i) -> bool:
	if state.stage != "management" or not can_place(index, cell):
		return false
	if (index == -1 and state.decor == cell) or (index in range(state.tables.size()) and state.tables[index] == cell):
		return false
	undo_stack.append(_placement_snapshot())
	redo_stack.clear()
	if index == -1:
		state.decor = cell
	elif index == state.tables.size():
		state.tables.append(cell)
	else:
		state.tables[index] = cell
	save(0)
	return true

func _placement_snapshot() -> Dictionary:
	return {"tables": state.tables.duplicate(), "decor": state.decor}

func restore_placement(undo: bool) -> void:
	var source := undo_stack if undo else redo_stack
	var destination := redo_stack if undo else undo_stack
	if state.stage != "management" or source.is_empty():
		return
	destination.append(_placement_snapshot())
	var placement: Dictionary = source.pop_back()
	state.tables = placement.tables
	state.decor = placement.decor
	save(0)

func _new_sim() -> Simulation:
	return Simulation.new(state.seed + (state.day - 1) * 137, {
		"menu": active_menu(), "tables": state.tables, "decor": state.decor,
		"profiles": state.opening_profiles.duplicate(true), "booking": state.booking,
		"discount": state.discount, "stars": state.stars,
	})

func open_shop() -> void:
	if state.stage != "management" or pending != "":
		return
	state.opening_profiles = state.profiles.duplicate(true)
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
	if tick >= scheduled.get("tick", 999999) and scheduled.id not in state.handled:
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
	if state.funds < int(effect.get("fee", 0)):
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
		if guest.seat < 0:
			guest.seat = party.visited_seat
		guest.loyalty = mini(100, guest.loyalty + maxi(0, roundi((sim._satisfaction(party) - 38.0) / 2.6)))
		if not was_regular and guest.loyalty >= REGULAR_LEVEL:
			regulars.append(guest.name)
	var wages := 0
	for rate in WAGES:
		wages += rate * HOURS
	var net := sim.revenue - sim.ingredient_cost - wages - FIXED_COST
	state.funds += net
	var satisfaction := sim.average_satisfaction()
	_change_stars((satisfaction - REPUTATION_BASELINE) * REPUTATION_RATE + float(state.event_stars))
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
	if state.day == 1:
		request_event("booking")
	save(0)

func leave_settlement() -> void:
	if state.stage != "settlement" or pending != "":
		return
	if state.day == DAYS:
		state.stage = "complete"
		save(0)
		return
	state.day += 1
	state.stage = "management"
	state.handled = []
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
