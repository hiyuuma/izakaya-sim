extends RefCounted

const SIZE := Vector2i(14, 10)
const TILE := Vector2(64, 32)
const ENTRY := Vector2i(12, 9)
const REGISTER := Vector2i(13, 7)
const PAY := Vector2i(12, 7)
const CASHIER := Vector2i(13, 8)
const PICKUP := Vector2i(10, 2)
const ENTRY_QUEUE := [Vector2i(11, 9), Vector2i(10, 9), Vector2i(9, 9), Vector2i(8, 9)]
const PAY_QUEUE := [PAY, Vector2i(12, 8), Vector2i(11, 8), Vector2i(10, 8)]
const COUNTER := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
	Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2)]
const TABLES := [Vector2i(3, 6), Vector2i(7, 6), Vector2i(10, 6)]
const CHAIR_OFFSETS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const SERVICE_OFFSETS := [Vector2i(0, -2), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(1, -1)]
const EQUIPMENT := {
	"grill": {"cell": Vector2i(9, 1), "access": Vector2i(9, 2), "capacity": 1},
	"drinks": {"cell": Vector2i(12, 1), "access": Vector2i(12, 2), "capacity": 1},
}

static func equipment(expanded: bool, shared_prep: bool = false) -> Dictionary:
	var result := EQUIPMENT.duplicate(true)
	if expanded:
		result["prep"] = {"cell": Vector2i(10, 0), "access": Vector2i(10, 1), "capacity": 1} if not shared_prep else {"access": PICKUP, "capacity": 1}
	return result

static func furniture(tables: Array = TABLES, decor: Vector2i = Vector2i(-1, -1), options: Dictionary = {}) -> Array[Dictionary]:
	var objects: Array[Dictionary] = [{"cell": REGISTER, "kind": "register"}]
	for cell in options.get("counters", COUNTER):
		objects.append({"cell": cell, "kind": "counter"})
	for cell in tables:
		objects.append({"cell": cell, "kind": "tatami" if options.is_empty() and tables.size() > 3 and cell == tables[3] else "table"})
	for item in options.get("tatamis", []):
		objects.append({"cell": item.cell, "kind": "tatami"})
	var stations := equipment(not options.is_empty(), options.get("shared_prep", false))
	for station in stations:
		if stations[station].has("cell"):
			objects.append({"cell": stations[station].cell, "kind": station})
	for item in options.get("decorations", []):
		objects.append({"cell": item.cell, "kind": "decor", "decor_id": item.id})
	if decor.x >= 0:
		objects.append({"cell": decor, "kind": "decor"})
	for group in seat_groups(tables, options):
		for seat in group.seats:
			objects.append({"cell": seat.cell, "kind": "chair"})
	return objects

static func seat_groups(tables: Array = TABLES, options: Dictionary = {}) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for cell in options.get("counters", COUNTER):
		groups.append({"owner": -1, "kind": "counter", "cell": cell, "seats": [
			{"cell": cell + Vector2i.DOWN, "access": cell + Vector2i(0, 2)}]})
	for cell in tables:
		var seats: Array[Dictionary] = []
		for i in CHAIR_OFFSETS.size():
			seats.append({"cell": cell + CHAIR_OFFSETS[i], "access": cell + SERVICE_OFFSETS[i]})
		groups.append({"owner": -1, "kind": "table", "cell": cell, "seats": seats})
	for item in options.get("tatamis", []):
		var cell: Vector2i = item.cell
		var seats: Array[Dictionary] = []
		if item.get("legacy", false):
			for i in CHAIR_OFFSETS.size():
				seats.append({"cell": cell + CHAIR_OFFSETS[i], "access": cell + SERVICE_OFFSETS[i]})
		else:
			for offset in range(1, 5):
				var cushion := cell + Vector2i(0, offset)
				seats.append({"cell": cushion, "access": cushion + Vector2i.RIGHT})
		groups.append({"owner": -1, "kind": "tatami", "cell": cell, "seats": seats})
	return groups

static func project(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * TILE.x, (cell.x + cell.y) * TILE.y) * 0.5
