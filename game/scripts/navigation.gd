extends RefCounted

const Layout = preload("res://data/layout.gd")
const RETRY_MINUTES := 1.5
const TRAFFIC_SCALE := 0.58

class Walker:
	var position: Vector2
	var cell: Vector2i
	var goal: Vector2i
	var route: Array[Vector2i] = []
	var moving := false
	var facing := Vector2i.RIGHT
	var retry_in := 0.0
	var congestion := 0.0
	var stalled := 0.0

	func _init(start: Vector2i) -> void:
		position = Vector2(start)
		cell = start
		goal = start

var grid := AStarGrid2D.new()
var moves := 0
var failures := 0
var reroutes := 0
var slowed_minutes := 0.0
var max_stalled := 0.0

func _init(objects: Array = Layout.furniture()) -> void:
	grid.region = Rect2i(Vector2i.ZERO, Layout.SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	for object in objects:
		grid.set_point_solid(object.cell)

func go(walker: Walker, goal: Vector2i) -> void:
	if walker.goal == goal and (walker.moving or walker.position == Vector2(goal)):
		return
	moves += 1
	walker.goal = goal
	walker.route.clear()
	# Finish the current tile transition before changing direction.
	if walker.position != Vector2(walker.cell):
		walker.route.append(walker.cell)
	walker.moving = true
	walker.retry_in = 0.0
	walker.congestion = 0.0

func _plan(walker: Walker, traffic: Dictionary) -> Array[Vector2i]:
	if not grid.region.has_point(walker.goal) or grid.is_point_solid(walker.goal):
		return []
	for cell in traffic:
		if cell != walker.goal and grid.region.has_point(cell) and not grid.is_point_solid(cell):
			grid.set_point_weight_scale(cell, 1.0 + 3.0 * traffic[cell])
	var path := grid.get_id_path(walker.cell, walker.goal)
	for cell in traffic:
		if grid.region.has_point(cell) and not grid.is_point_solid(cell):
			grid.set_point_weight_scale(cell, 1.0)
	if not path.is_empty():
		path.pop_front()
	return path

func advance(walker: Walker, traffic: Dictionary, dt: float, pace: float) -> bool:
	# False is a failed move after retries. The caller owns task recovery.
	if not walker.moving:
		return true
	if walker.position == Vector2(walker.cell):
		if walker.cell == walker.goal:
			walker.moving = false
			walker.stalled = 0.0
			return true
		if walker.route.is_empty():
			walker.retry_in -= dt
			if walker.retry_in <= 0.0:
				walker.route = _plan(walker, {})
				walker.retry_in = RETRY_MINUTES
			if walker.route.is_empty():
				walker.stalled += dt
				max_stalled = maxf(max_stalled, walker.stalled)
				if walker.stalled >= 3.0 * RETRY_MINUTES:
					failures += 1
					walker.moving = false
					walker.stalled = 0.0
					return false
				return true
		elif walker.congestion >= RETRY_MINUTES:
			var alternate := _plan(walker, traffic)
			if not alternate.is_empty() and alternate != walker.route:
				walker.route = alternate
				reroutes += 1
			walker.congestion = 0.0
	var next: Vector2i = walker.route.front()
	var nearby := int(traffic.get(next, 0)) > 0
	if next != walker.cell:
		nearby = nearby or int(traffic.get(walker.cell, 0)) > 1
	if nearby:
		pace *= TRAFFIC_SCALE
		walker.congestion += dt
		slowed_minutes += dt
	else:
		walker.congestion = maxf(0.0, walker.congestion - dt)
	var direction := Vector2(next) - walker.position
	if not direction.is_zero_approx():
		walker.facing = Vector2i(direction.sign())
	walker.position = walker.position.move_toward(Vector2(next), dt * pace)
	if walker.position == Vector2(next):
		walker.cell = next
		walker.route.pop_front()
		walker.moving = next != walker.goal
	walker.stalled = 0.0
	return true
