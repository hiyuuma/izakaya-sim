extends RefCounted

const CHARACTERS := ["hall", "salaryman", "kitchen", "office", "date_man", "date_woman", "student", "tourist", "banquet"]
const GUESTS := ["salaryman", "office", "date_man", "student", "tourist", "banquet"]
const STATES := ["idle", "walk", "cook", "serve", "seat", "cash", "greet", "stagger"]
const ROOM := ["floor0", "floor1", "floor2", "mat", "wall", "entry", "pickup", "register", "counter",
	"table", "tatami", "chair", "grill", "drinks", "prep", "decor0", "decor1", "decor2", "decor3",
	"decor4", "decor5", "smoke", "steam", "title"]
var textures := {}

func _init() -> void:
	for key in CHARACTERS + ROOM:
		var path := "res://art/%s.png" % key
		if ResourceLoader.exists(path):
			textures[key] = load(path) as Texture2D

static func guest(kind: int, member: int) -> String:
	return "date_woman" if kind == 2 and member % 2 == 1 else GUESTS[kind]

static func direction(facing: Vector2i) -> int:
	# Orthographic source poses serve the four projected directions.
	return int({Vector2i.DOWN: 0, Vector2i.RIGHT: 1, Vector2i.UP: 2, Vector2i.LEFT: 3}.get(facing, 0))

static func action(moving: bool, seated: bool, task: String, phase: int, drunk: bool) -> String:
	if seated:
		return "seat"
	if task == "serve" and phase == 1:
		return "serve"
	if moving:
		return "stagger" if drunk else "walk"
	return String({"cook": "cook", "cash": "cash", "guide": "greet", "serve": "serve"}.get(task, "idle"))

static func frame(state: String, facing: int, seconds: float) -> Rect2:
	var animated_stride := state in ["walk", "stagger"]
	var column := int(seconds * (8 if animated_stride else 4)) % (4 if animated_stride else 2)
	return Rect2(column * 32, (STATES.find(state) * 4 + facing) * 44, 32, 44)

func draw_part(canvas: CanvasItem, key: String, point: Vector2, factor: float) -> bool:
	var texture: Texture2D = textures.get(key)
	if texture == null:
		return false
	var dimensions := Vector2(64, 64) * factor
	canvas.draw_texture_rect(texture, Rect2((point - Vector2(32, 48) * factor).round(), dimensions), false)
	return true

func draw_person(canvas: CanvasItem, key: String, point: Vector2, facing: int, state: String, seconds: float) -> bool:
	var texture: Texture2D = textures.get(key)
	if texture == null:
		return false
	canvas.draw_texture_rect_region(texture, Rect2(point - Vector2(16, 43), Vector2(32, 44)),
		frame(state, facing, seconds))
	return true
