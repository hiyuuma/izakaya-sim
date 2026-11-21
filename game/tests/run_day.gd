extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const Navigation = preload("res://scripts/navigation.gd")

func _initialize() -> void:
	var passed := _check_congestion()
	for seed_value in [721, 20261122, 1, 2, 42, 99, 31337, 727]:
		var day_passed := _run_day(seed_value)
		passed = day_passed and passed
	print("Phase 2: %s" % ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)

func _check_congestion() -> bool:
	var nav := Navigation.new()
	# Row 1 offers a clear bypass when the walker replans at (2, 0).
	var walker := Navigation.Walker.new(Vector2i(0, 0))
	var goal := Vector2i(6, 0)
	nav.go(walker, goal)
	var traffic := {Vector2i(1, 0): 2, Vector2i(2, 0): 2, Vector2i(3, 0): 2}
	for tick in 120:
		nav.advance(walker, traffic, Simulation.STEP, 2.0)
		if not walker.moving:
			break
	var passed := walker.position == Vector2(goal) and nav.reroutes > 0 and nav.slowed_minutes > 0
	print("congestion: slowed=%.3f min reroutes=%d reached=%s %s" % [
		nav.slowed_minutes, nav.reroutes, walker.position == Vector2(goal), "PASS" if passed else "FAIL"])
	return passed

func _run_day(seed_value: int) -> bool:
	var sim := Simulation.new(seed_value)
	var max_stop := 0.0
	var stop_lengths := {}
	for tick in int((Simulation.CLOSE - Simulation.OPEN) / Simulation.STEP):
		var moving := {}
		for party in sim.parties:
			for member in party.members:
				if member.moving:
					moving[member] = member.position
		for worker in sim.hall + sim.kitchen:
			if worker.body.moving:
				moving[worker.body] = worker.body.position
		sim.step()
		var current_stops := {}
		for walker in moving:
			if walker.position == moving[walker]:
				var stopped := float(stop_lengths.get(walker, 0.0)) + Simulation.STEP
				current_stops[walker] = stopped
				max_stop = maxf(max_stop, stopped)
		stop_lengths = current_stops
	var nav := sim.navigation
	var stop := maxf(max_stop, nav.max_stalled)
	var failure_rate := float(nav.failures) / maxi(1, nav.moves)
	var passed := sim.revenue > 0 and sim.arrived == sim.departed and sim.finished \
		and stop < 30.0 and nav.moves > 0 and failure_rate < 0.01 \
		and sim.served_rounds > 0 and sim.paid_guests > 0 and sim.ingredient_cost > 0
	print(("seed=%d %s sales=%d cost=%d arrived=%d departed=%d remaining=%d paid=%d " +
		"satisfaction=%.2f rounds=%d extra=%d parties=%s cancelled_at_close=%d " +
		"max_travel_stop=%.3fmin moves=%d failures=%d (%.3f%%) reroutes=%d slowed=%.3fmin") % [
		seed_value, "PASS" if passed else "FAIL", sim.revenue, sim.ingredient_cost, sim.arrived,
		sim.departed, sim.headcount(), sim.paid_guests, sim.average_satisfaction(), sim.served_rounds,
		sim.extra_rounds, sim.party_counts, sim.closing_rounds_cancelled, stop, nav.moves, nav.failures,
		failure_rate * 100.0, nav.reroutes, nav.slowed_minutes])
	return passed
