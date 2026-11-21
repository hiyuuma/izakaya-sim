extends RefCounted

const Layout = preload("res://data/layout.gd")
const Navigation = preload("res://scripts/navigation.gd")

static func can_place(tables: Array, decor: Vector2i, index: int, target: Vector2i) -> bool:
	var bounds := Rect2i(Vector2i.ZERO, Layout.SIZE)
	if not bounds.has_point(target):
		return false
	var next := tables.duplicate()
	if index == -1:
		decor = target
	elif index == next.size():
		next.append(target)
	else:
		next[index] = target
	return valid(next, decor)

static func valid(tables: Array, decor: Vector2i, options: Dictionary = {}) -> bool:
	var bounds := Rect2i(Vector2i.ZERO, Layout.SIZE)
	var reserved := Layout.ENTRY_QUEUE + Layout.PAY_QUEUE + [Layout.ENTRY, Layout.PICKUP, Layout.CASHIER]
	for equipment in Layout.equipment(not options.is_empty(), options.get("shared_prep", false)).values():
		reserved.append(equipment.access)
	for group in Layout.seat_groups(tables, options):
		for seat in group.seats:
			reserved.append(seat.access)
	var occupied := {}
	var objects := Layout.furniture(tables, decor, options)
	for item in objects:
		if not bounds.has_point(item.cell) or item.cell in reserved or occupied.has(item.cell):
			return false
		occupied[item.cell] = true
	for cell in reserved:
		if not bounds.has_point(cell):
			return false
	var nav := Navigation.new(objects)
	for y in Layout.SIZE.y:
		for x in Layout.SIZE.x:
			var cell := Vector2i(x, y)
			if not occupied.has(cell) and nav.grid.get_id_path(Layout.ENTRY, cell).is_empty():
				return false
	return true
