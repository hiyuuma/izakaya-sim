extends RefCounted

const Layout = preload("res://data/layout.gd")
const Navigation = preload("res://scripts/navigation.gd")
const Management = preload("res://data/management.gd")
const STEP := 0.125
const OPEN := 17 * 60
const CLOSE := 24 * 60
const LAST_ENTRY := CLOSE - 36
const CLEAR_TABLES := CLOSE - 25
const INITIAL_FUNDS := 500_000

enum State {ENTRY, GUIDED, ORDER, FOOD, EAT, PAY, LEAVE, DONE}
enum Kind {SOLO, GROUP, COUPLE}

class Party:
	var id: int
	var regular := -1
	var favorite := ""
	var preferred_seat := -1
	var visited_seat := -1
	var paid := false
	var price_fairness := 0.0
	var mood := 0.0
	var final_parts := {}
	var kind: int
	var members: Array[Navigation.Walker] = []
	var state := State.ENTRY
	var age := 0.0
	var duration := 0.0
	var seat_group := -1
	var tab := 0
	var rounds := 0
	var waited := 0.0
	var quality := 0.0
	var served_items := 0
	var patience := 0.0
	var budget := 0
	var intoxication := 0.0
	var hospitality := 0.0
	var congestion := 0.0
	var pairing := ""
	var pairing_bonus := 0.0
	var tasted: Array[String] = []

class Worker:
	var body: Navigation.Walker
	var station := ""
	var name := ""
	var speed := 5.0
	var stamina := 1.0
	var skill: float
	var task: Dictionary = {}
	var phase := 0
	var remaining := 0.0

var navigation: Navigation
var furniture: Array[Dictionary]
var campaign := false
var profiles: Array = []
var returning := 0
var visited_today := {}
var expanded := false
var day := 1
var discovered_pairings := {}
var known_pairings := {}
var equipment: Dictionary
var equipment_levels := {}
var reservation := 0
var discount := 0.0
var ambience := 0.0
var reputation := 1.0
var sales_by_hour := [0, 0, 0, 0, 0, 0, 0]
var popularity := {}
var random := RandomNumberGenerator.new()
var seats := Layout.seat_groups()
var menu: Array
var parties: Array[Party] = []
var hall: Array[Worker] = []
var kitchen: Array[Worker] = []
var hall_queue: Array[Dictionary] = []
var tickets: Array[Dictionary] = []
var checkout: Array[Party] = []
var active_equipment: Dictionary = {}
var minute := float(OPEN)
var next_arrival := 0.0
var finished := false
var revenue := 0
var ingredient_cost := 0
var arrived := 0
var departed := 0
var paid_guests := 0
var satisfaction_total := 0.0
var served_rounds := 0
var extra_rounds := 0
var party_counts := [0, 0, 0]
var closing_rounds_cancelled := 0
var movement_errors := 0

func _init(seed_value: int = 721, options: Dictionary = {}) -> void:
	random.seed = seed_value
	menu = JSON.parse_string(FileAccess.get_file_as_string("res://data/menu.json"))
	campaign = not options.is_empty()
	var layout: Dictionary = options.get("layout", {})
	expanded = not layout.is_empty()
	equipment = Layout.equipment(expanded, layout.get("shared_prep", false))
	equipment_levels = options.get("equipment", {})
	known_pairings = options.get("pairings", {})
	day = options.get("day", 1)
	furniture = Layout.furniture(options.get("tables", Layout.TABLES), options.get("decor", Vector2i(-1, -1)), layout)
	navigation = Navigation.new(furniture)
	if campaign:
		seats = Layout.seat_groups(options.tables, layout)
		menu = options.menu
		profiles = options.profiles
		reputation = options.stars
		reservation = options.booking
		discount = options.discount
		var decor: Vector2i = options.decor
		ambience = 3.0 if decor.x == 0 or decor.y == 0 else 5.0
		for item in layout.get("decorations", []):
			ambience += float(Management.DECOR[item.id][2])
		ambience = minf(ambience, 18.0)
	for person in options.get("staff", Management.STARTERS):
		var station: String = person.station
		var cell: Vector2i = equipment[station].access if not station.is_empty() else (Layout.PAY if hall.is_empty() else Layout.PICKUP)
		var worker := Worker.new()
		worker.skill = minf(0.99, person.skill + int(person.xp) * 0.003)
		worker.station = station
		worker.name = person.name
		worker.speed = person.speed
		worker.stamina = person.stamina if expanded else 1.0
		worker.body = Navigation.Walker.new(cell)
		if person.role == "hall":
			hall.append(worker)
		else:
			kitchen.append(worker)

func _pace(worker: Worker) -> float:
	var late := clampf((minute - 21.0 * 60.0) / 180.0, 0.0, 1.0)
	return 1.0 - late * (1.0 - worker.stamina) * 0.32

func step() -> void:
	if finished:
		return
	minute += STEP
	if minute >= next_arrival and minute < LAST_ENTRY:
		_arrive()
	var traffic := {}
	for party in parties:
		if party.state in [State.ENTRY, State.GUIDED, State.PAY, State.LEAVE]:
			for member in party.members:
				_count_traffic(traffic, member)
	for worker in hall + kitchen:
		_count_traffic(traffic, worker.body)
	for party in parties:
		if party.state in [State.ENTRY, State.GUIDED, State.PAY, State.LEAVE]:
			for member in party.members:
				if member.moving and int(traffic.get(member.cell, 0)) > 1:
					party.congestion += STEP / party.members.size()
				if not navigation.advance(member, traffic, STEP, 4.4):
					movement_errors += 1
					# Abandon the party's current service and route everyone out.
					if party.state != State.LEAVE:
						_request_exit(party)
		_update_party(party)
	_update_queues()
	for worker in hall:
		if not navigation.advance(worker.body, traffic, STEP, worker.speed * _pace(worker)):
			movement_errors += 1
			if not worker.task.is_empty():
				hall_queue.push_front(worker.task)
			worker.task = {}
		_update_hall(worker)
	for worker in kitchen:
		if not navigation.advance(worker.body, traffic, STEP, worker.speed * _pace(worker)):
			movement_errors += 1
			_release_equipment(worker)
			if not worker.task.is_empty():
				tickets.push_front(worker.task)
			worker.task = {}
		_update_kitchen(worker)
	if minute >= CLOSE and arrived == departed:
		finished = true

func _count_traffic(traffic: Dictionary, body: Navigation.Walker) -> void:
	traffic[body.cell] = int(traffic.get(body.cell, 0)) + 1

func _arrive() -> void:
	var party := Party.new()
	party.id = parties.size()
	var hour := minute / 60.0
	var roll := random.randf()
	if hour < 19.0:
		party.kind = Kind.SOLO if roll < 0.72 else (Kind.COUPLE if roll < 0.93 else Kind.GROUP)
		next_arrival = minute + random.randf_range(12.0, 18.0)
	elif hour < 21.0:
		party.kind = Kind.GROUP if roll < 0.58 else (Kind.COUPLE if roll < 0.82 else Kind.SOLO)
		next_arrival = minute + random.randf_range(8.0, 13.0)
	else:
		party.kind = Kind.COUPLE if roll < 0.40 else (Kind.SOLO if roll < 0.85 else Kind.GROUP)
		next_arrival = minute + random.randf_range(11.0, 17.0)
	var count := 1
	match party.kind:
		Kind.COUPLE: count = 2
		Kind.GROUP: count = random.randi_range(3, 4)
	if campaign:
		next_arrival -= minf(1.5, (reputation - 1.0) * 0.75)
		if party.id == 0 and reservation > 0:
			count = reservation
			party.kind = Kind.GROUP if count == 4 else Kind.COUPLE
		elif party.id in [1, 5, 10, 16, 20, 24] and (expanded or returning < 4) and returning < profiles.size():
			var index := _profile_for_visit() if expanded else returning
			var profile: Dictionary = profiles[index]
			party.regular = index
			visited_today[index] = true
			returning += 1
			party.kind = profile.kind
			count = profile.count
			party.favorite = profile.favorite
			if expanded:
				party.preferred_seat = seats.find_custom(func(group: Dictionary) -> bool: return group.cell == profile.get("seat_cell") and group.kind == profile.get("seat_kind"))
			else:
				party.preferred_seat = profile.seat
	party.budget = count * [2400, 3100, 2750][party.kind]
	party.patience = float([12, 17, 15][party.kind])
	for i in count:
		party.members.append(Navigation.Walker.new(Layout.ENTRY))
	parties.append(party)
	party_counts[party.kind] += 1
	arrived += count

func _profile_for_visit() -> int:
	var best := -1
	var best_score := -INF
	var weekday := (day - 1) % 7
	for index in profiles.size():
		if visited_today.has(index):
			continue
		var guest: Dictionary = profiles[index]
		var distance := absi(weekday - int(guest.weekday))
		var score := 12.0 - 2.0 * mini(distance, 7 - distance)
		score -= 1.7 * absf(minute / 60.0 - float(guest.hour))
		score += float(guest.loyalty) * 0.025
		if score > best_score:
			best = index
			best_score = score
	return best

func _transition(party: Party, state: int) -> void:
	party.state = state
	party.age = 0.0

func _all_at_goal(party: Party) -> bool:
	for member in party.members:
		if member.moving or member.position != Vector2(member.goal):
			return false
	return true

func _send_party(party: Party, goal: Vector2i) -> void:
	for member in party.members:
		navigation.go(member, goal)

func _update_party(party: Party) -> void:
	party.age += STEP
	match party.state:
		State.ENTRY:
			party.waited += STEP
			if party.age >= party.patience or minute >= LAST_ENTRY:
				_request_exit(party)
		State.GUIDED:
			party.waited += STEP
			if minute >= CLEAR_TABLES:
				_request_exit(party)
			elif _all_at_goal(party):
				_transition(party, State.ORDER)
				_queue_hall(party, "order", State.ORDER)
		State.ORDER, State.FOOD:
			party.waited += STEP
			if minute >= CLEAR_TABLES or _satisfaction(party) < 28.0:
				if party.state == State.FOOD:
					closing_rounds_cancelled += int(minute >= CLEAR_TABLES)
				_request_checkout(party)
		State.EAT:
			if minute >= CLEAR_TABLES or party.age >= party.duration:
				var extra_chance := (float([0.34, 0.58, 0.5][party.kind]) + 0.16 * int(not party.pairing.is_empty())) * (1.0 - party.intoxication)
				if minute < LAST_ENTRY and party.rounds == 1 and party.tab < party.budget \
						and _satisfaction(party) >= 50.0 and random.randf() < extra_chance:
					_transition(party, State.ORDER)
					_queue_hall(party, "order", State.ORDER)
				else:
					_request_checkout(party)
		State.LEAVE:
			if _all_at_goal(party):
				_transition(party, State.DONE)
				departed += party.members.size()
				party.final_parts = satisfaction_parts(party)
				satisfaction_total += _satisfaction(party) * party.members.size()

func _update_queues() -> void:
	var waiting := 0
	for party in parties:
		if party.state != State.ENTRY:
			continue
		if party.seat_group < 0:
			var candidates := range(seats.size())
			if party.preferred_seat in candidates:
				candidates.erase(party.preferred_seat)
				candidates.push_front(party.preferred_seat)
			for index in candidates:
				var group: Dictionary = seats[index]
				if group.owner < 0 and group.seats.size() >= party.members.size():
					group.owner = party.id
					party.seat_group = index
					party.visited_seat = index
					_queue_hall(party, "guide", State.ENTRY)
					break
		_send_party(party, Layout.ENTRY_QUEUE[mini(waiting, Layout.ENTRY_QUEUE.size() - 1)])
		waiting += 1
	for index in checkout.size():
		_send_party(checkout[index], Layout.PAY_QUEUE[mini(index, Layout.PAY_QUEUE.size() - 1)])
	if not checkout.is_empty() and _all_at_goal(checkout.front()):
		var first: Party = checkout.front()
		if first.duration == 0.0:
			first.duration = 1.0
			_queue_hall(first, "cash", State.PAY)

func _service_cell(party: Party) -> Vector2i:
	return seats[party.seat_group].seats[0].access

func _queue_hall(party: Party, kind: String, state: int) -> void:
	hall_queue.append({"party": party, "kind": kind, "state": state})

func _request_checkout(party: Party) -> void:
	if party.seat_group >= 0:
		seats[party.seat_group].owner = -1
		party.seat_group = -1
	if party.tab == 0:
		_request_exit(party)
		return
	_transition(party, State.PAY)
	party.duration = 0.0
	checkout.append(party)

func _request_exit(party: Party) -> void:
	if party.seat_group >= 0:
		seats[party.seat_group].owner = -1
		party.seat_group = -1
	checkout.erase(party)
	_transition(party, State.LEAVE)
	_send_party(party, Layout.ENTRY)

func _update_hall(worker: Worker) -> void:
	if not worker.task.is_empty():
		var party: Party = worker.task.party
		if party.state != worker.task.state:
			worker.task = {}
	if worker.task.is_empty():
		var chosen := -1
		var priority := -1
		for index in hall_queue.size():
			var task: Dictionary = hall_queue[index]
			var party: Party = task.party
			if party.state == task.state:
				var rank := int({"guide": 0, "order": 1, "serve": 2, "cash": 3}[task.kind])
				if rank > priority:
					chosen = index
					priority = rank
		if chosen < 0:
			hall_queue = hall_queue.filter(func(task: Dictionary) -> bool: return task.party.state == task.state)
			return
		worker.task = hall_queue.pop_at(chosen)
		worker.phase = 0
		worker.remaining = (1.2 - worker.skill) / _pace(worker)
		var party: Party = worker.task.party
		var destination := Layout.PICKUP
		match worker.task.kind:
			"guide": destination = party.members[0].goal
			"order": destination = _service_cell(party)
			"cash": destination = Layout.CASHIER
		navigation.go(worker.body, destination)
		return
	if worker.body.moving:
		return
	var party: Party = worker.task.party
	if worker.task.kind == "guide" and not _all_at_goal(party):
		navigation.go(worker.body, party.members[0].goal)
		return
	if worker.task.kind == "serve" and worker.phase == 0:
		worker.phase = 1
		navigation.go(worker.body, _service_cell(party))
		return
	worker.remaining -= STEP
	if worker.remaining > 0.0:
		return
	party.hospitality = maxf(party.hospitality, worker.skill)
	match worker.task.kind:
		"guide":
			_transition(party, State.GUIDED)
			for i in party.members.size():
				navigation.go(party.members[i], seats[party.seat_group].seats[i].access)
			navigation.go(worker.body, _service_cell(party))
		"order":
			_place_order(party)
		"serve":
			_serve(party, worker.task.order)
		"cash":
			party.paid = true
			revenue += party.tab
			sales_by_hour[clampi(int((minute - OPEN) / 60.0), 0, 6)] += party.tab
			paid_guests += party.members.size()
			_request_exit(party)
	worker.task = {}

func _item_weight(party: Party, dish: Dictionary) -> int:
	var weight := int(dish.affinity[party.kind])
	if campaign:
		var ratio := float(dish.price) / float(dish.recommended)
		weight += 5 if party.favorite == dish.name else 0
		weight = maxi(1, roundi(weight / (ratio * ratio)))
	return weight

func _choose_item(party: Party, station: String) -> Dictionary:
	var total := 0
	var options: Array[Dictionary] = []
	for dish in menu:
		if (dish.station != "drinks" if station == "food" else dish.station == station):
			options.append(dish)
			total += _item_weight(party, dish)
	var pick := random.randi_range(1, total)
	for dish in options:
		pick -= _item_weight(party, dish)
		if pick <= 0:
			return dish
	return options.back()

func _place_order(party: Party) -> void:
	_transition(party, State.FOOD)
	var order := {"pending": 0, "quality": 0.0, "price": 0, "items": 0, "drinks": 0, "fairness": 0.0, "counts": {}}
	for i in party.members.size():
		var stations := ["food", "drinks"] if party.rounds == 0 else ["drinks"]
		for station in stations:
			var dish := _choose_item(party, station)
			# Batch equal dishes from a party on one equipment slot.
			var batch: Dictionary = {}
			for ticket in tickets:
				if ticket.party == party and ticket.dish == dish:
					batch = ticket
					break
			if batch.is_empty():
				tickets.append({"party": party, "order": order, "dish": dish, "quantity": 1})
				order.pending += 1
			else:
				batch.quantity += 1
			if campaign:
				order.fairness += clampf((1.0 - float(dish.price) / float(dish.recommended)) * 35.0, -75, 18)
				order.counts[dish.name] = int(order.counts.get(dish.name, 0)) + 1
			order.price += int(dish.price)
			order.items += 1
			order.drinks += int(station == "drinks")

func _update_kitchen(worker: Worker) -> void:
	if worker.task.is_empty():
		_assign_ticket(worker)
		return
	if worker.body.moving:
		return
	if worker.phase == 0:
		worker.remaining -= STEP
		if worker.remaining > 0.0:
			return
		_release_equipment(worker)
		ingredient_cost += roundi(int(worker.task.dish.cost) * int(worker.task.quantity) * (1.0 - discount))
		worker.phase = 1
		navigation.go(worker.body, Layout.PICKUP)
		return
	var party: Party = worker.task.party
	if party.state == State.FOOD:
		var order: Dictionary = worker.task.order
		order.quality += float(worker.task.quantity) * clampf(
			float(worker.task.dish.quality) + (float(worker.task.skill) - 0.65) * 28.0 + random.randf_range(-5, 5), 0, 100)
		order.pending -= 1
		if order.pending == 0:
			_queue_hall(party, "serve", State.FOOD)
			hall_queue.back()["order"] = order
	worker.task = {}

func _assign_ticket(worker: Worker) -> void:
	for index in tickets.size():
		var ticket: Dictionary = tickets[index]
		var party: Party = ticket.party
		if party.state != State.FOOD:
			continue
		var station: String = ticket.dish.station
		var station_data: Dictionary = equipment[station]
		var level := int(equipment_levels.get(station, 1))
		var active := int(active_equipment.get(station, 0))
		if active >= int(station_data.capacity) + level - 1:
			continue
		var skill := worker.skill if station == worker.station else worker.skill * 0.72
		active_equipment[station] = active + 1
		worker.task = tickets.pop_at(index)
		worker.task["equipment"] = station
		worker.task["skill"] = skill
		worker.phase = 0
		worker.remaining = float(ticket.dish.minutes) * (1.0 + 0.2 * (int(ticket.quantity) - 1)) / ((0.65 + skill) * _pace(worker) * (1.0 + 0.2 * (level - 1)))
		navigation.go(worker.body, station_data.access)
		return
	tickets = tickets.filter(func(ticket: Dictionary) -> bool: return ticket.party.state == State.FOOD)

func _release_equipment(worker: Worker) -> void:
	if worker.phase == 0 and not worker.task.is_empty():
		active_equipment[worker.task.equipment] -= 1

func _apply_pairing(party: Party, counts: Dictionary) -> void:
	for dish in Management.PAIRINGS:
		var drink: String = Management.PAIRINGS[dish]
		if counts.has(dish) and counts.has(drink):
			if party.pairing.is_empty():
				party.pairing = "「%sには%sだね」" % [dish, drink]
			party.pairing_bonus = 7.0
			if not known_pairings.has(dish):
				discovered_pairings[dish] = drink

func _serve(party: Party, order: Dictionary) -> void:
	if expanded:
		_apply_pairing(party, order.counts)
		for dish in menu:
			if dish.has("trial") and order.counts.has(dish.name) and dish.name not in party.tasted:
				party.tasted.append(dish.name)
	party.tab += int(order.price)
	party.quality += float(order.quality)
	party.price_fairness += order.fairness
	for dish in order.counts:
		popularity[dish] = int(popularity.get(dish, 0)) + int(order.counts[dish])
	party.served_items += int(order.items)
	party.intoxication = minf(0.85, party.intoxication + 0.23 * float(order.drinks) / party.members.size())
	party.rounds += 1
	served_rounds += 1
	extra_rounds += int(party.rounds > 1)
	_transition(party, State.EAT)
	party.duration = float([9, 14, 12][party.kind]) * (1.0 if party.rounds == 1 else 0.56)

func satisfaction_parts(party: Party) -> Dictionary:
	if not party.final_parts.is_empty():
		return party.final_parts
	var quality := party.quality / party.served_items if party.served_items > 0 else 54.0
	var price_ratio := float(party.tab) / party.budget
	var fairness := party.price_fairness / maxi(1, party.served_items)
	var value := clampf(96.0 - 32.0 * price_ratio - 50.0 * maxf(0.0, price_ratio - 1.0) + fairness, 0, 100)
	return {"quality": 0.45 * quality, "price": 0.30 * value, "service": party.hospitality * 6.0 + party.pairing_bonus,
		"wait": -1.4 * party.waited, "ambience": 21.0 + ambience + party.mood - 0.35 * party.congestion}

func _satisfaction(party: Party) -> float:
	var parts := satisfaction_parts(party)
	return clampf(parts.quality + parts.price + parts.service + parts.wait + parts.ambience, 0.0, 100.0)

func satisfaction_breakdown() -> Dictionary:
	var totals := {"quality": 0.0, "price": 0.0, "service": 0.0, "wait": 0.0, "ambience": 0.0}
	for party in parties:
		var parts := satisfaction_parts(party)
		for key in totals:
			totals[key] += float(parts[key]) * party.members.size() / maxi(1, arrived)
	return totals

func average_satisfaction() -> float:
	var total := satisfaction_total
	for party in parties:
		if party.state != State.DONE:
			total += _satisfaction(party) * party.members.size()
	return total / maxi(1, arrived)

func funds() -> int:
	return INITIAL_FUNDS + revenue - ingredient_cost

func headcount() -> int:
	return arrived - departed

func apply_live_choice(event_id: String, choice: int, effect: Dictionary) -> void:
	ingredient_cost += int(effect.get("cost", 0))
	var loudest: Party
	for party in parties:
		if party.state in [State.ORDER, State.FOOD, State.EAT]:
			party.mood += float(effect.get("mood", 0.0))
		if party.state == State.EAT and (loudest == null or party.intoxication > loudest.intoxication):
			loudest = party
	if event_id == "drunk" and choice == 1 and loudest != null:
		_request_checkout(loudest)
