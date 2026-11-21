extends SceneTree

const ShopArt = preload("res://scripts/shop_art.gd")
const Layout = preload("res://data/layout.gd")
const Navigation = preload("res://scripts/navigation.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL: ", label)

func _run() -> void:
	var game := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for key in ShopArt.CHARACTERS + ShopArt.ROOM:
		_check(game.art.textures.get(key) is Texture2D, "texture " + key)
	for key in ShopArt.CHARACTERS:
		var texture: Texture2D = game.art.textures.get(key)
		_check(texture != null and texture.get_size() == Vector2(128, 1408), "sheet " + key)
	for name in ["entry", "greet", "order", "toast", "cash", "cook"]:
		var voice: AudioStreamPlayer = game.audio.voices[game.audio.next_voice]
		game.audio.play_effect(name)
		_check(voice.stream is AudioStreamWAV and voice.playing, "sound " + name)
	_check(game.audio.music.playing and game.audio.music.stream is AudioStreamOggVorbis
		and game.audio.music.stream.loop, "management music")
	game._enter_game()
	game.campaign.open_shop()
	game._render()
	_check(game.audio.music.playing and game.audio.music.stream == game.audio.tracks.get("service"), "service music")
	var nav := Navigation.new([])
	var actor := Navigation.Walker.new(Vector2i(2, 2))
	_check(ShopArt.action(actor.moving, false, "", 0, false) == "idle", "idle")
	for delta in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT]:
		var base := actor.cell
		nav.go(actor, base + delta)
		nav.advance(actor, {}, .125, 1.0)
		_check(actor.facing == delta and ShopArt.action(actor.moving, false, "", 0, false) == "walk", "walk facing " + str(delta))
		nav.advance(actor, {}, 1, 1)
	_check(ShopArt.action(false, true, "", 0, false) == "seat", "seated")
	_check(ShopArt.action(false, false, "cook", 0, false) == "cook", "cook")
	_check(ShopArt.action(true, false, "serve", 1, false) == "serve", "tray in transit")
	_check(ShopArt.action(false, false, "cash", 0, false) == "cash", "cash")
	_check(ShopArt.action(false, false, "guide", 0, false) == "greet", "greet")
	_check(ShopArt.action(true, false, "", 0, true) == "stagger", "stagger")
	_check(ShopArt.frame("walk", 2, 0) != ShopArt.frame("walk", 2, .25), "walking advances")
	_check(ShopArt.frame("idle", 2, 0) != ShopArt.frame("idle", 2, .25), "idle advances")
	_check(ShopArt.guest(2, 0) != ShopArt.guest(2, 1), "couple variants")
	var ids := {}
	for facing in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		ids[ShopArt.direction(facing)] = true
	_check(ids.size() == 4, "four distinct directions")
	game.audio.last_played.clear()
	for i in 1150:
		game.campaign.step()
		if game.campaign.pending != "":
			game.campaign.choose(0)
	_check(game.audio.last_played.size() == 6, "all six effects triggered by the simulation")
	game.queue_free()
	await process_frame
	print("Phase 6: %s | %d/%d checks passed" % ["PASS" if failures == 0 else "FAIL", checks - failures, checks])
	quit(int(failures > 0))
