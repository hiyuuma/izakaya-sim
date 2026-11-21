extends RefCounted

static func run(game: Node2D) -> void:
	var folder := OS.get_environment("IZAKAYA_SHOTS")
	if folder.is_empty():
		game.get_tree().quit(1)
		return
	game._enter_game()
	game.campaign.open_shop()
	for i in 1150:
		game.campaign.step()
	game._render()
	if not await _save(game, folder.path_join("service.png")):
		game.get_tree().quit(1)
		return
	while game.campaign.state.stage == "service":
		game.campaign.step()
	game.campaign.choose(0)
	game._render()
	var captured := await _save(game, folder.path_join("settlement.png"))
	game.get_tree().quit(0 if captured else 1)

static func _save(game: Node2D, path: String) -> bool:
	await game.get_tree().process_frame
	await RenderingServer.frame_post_draw
	return game.get_viewport().get_texture().get_image().save_png(path) == OK
