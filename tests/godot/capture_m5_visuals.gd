extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/bootstrap/main.tscn")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_capture_visuals")


func _capture_visuals() -> void:
	var output_dir: String = OS.get_environment("SOLARWORLD_VISUAL_OUTPUT_DIR")
	if output_dir.is_empty():
		push_error("SOLARWORLD_VISUAL_OUTPUT_DIR must point to the screenshot output directory.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Could not create visual screenshot directory: " + output_dir)
		quit(1)
		return

	var game: Node = MAIN_SCENE.instantiate()
	root.add_child(game)
	await _wait_frames(8)
	var player: PlayerController = game.get_node_or_null("Player") as PlayerController
	var world_manager: WorldManager = game.get_node_or_null("WorldManager") as WorldManager
	var hud: FoundationHUD = game.get_node_or_null("HUD") as FoundationHUD
	if player == null or world_manager == null or hud == null:
		push_error("The main scene is missing its player, world manager, or HUD.")
		quit(1)
		return
	var island: IslandScene = world_manager.get_active_island()
	if island == null:
		push_error("The main scene did not load its active island.")
		quit(1)
		return

	# Capture the real Farm panel after the project's live farming systems initialize.
	hud.show_farm_panel(true)
	await _wait_frames(3)
	var farm_panel: Control = hud.get_node_or_null("HudRoot/FarmPanel") as Control
	if farm_panel == null or not farm_panel.visible:
		push_error("The live Farm panel could not be opened for visual capture.")
		_failures += 1
	else:
		var farming_capture_succeeded: bool = await _save_viewport_png(
			output_dir.path_join("m5-farming-panel.png")
		)
		if not farming_capture_succeeded:
			_failures += 1
	hud.show_farm_panel(false)

	# Position the player beside the authored Mossback and show a completed feed interaction.
	var farming: FarmingSystem = game.get_node_or_null("FarmingSystem") as FarmingSystem
	var animals: Array[FarmAnimal] = island.get_farm_runtime().get_animals()
	if farming == null or animals.is_empty():
		push_error("Live M5 farming or authored animal services were unavailable.")
		_failures += 1
	else:
		var starter_pack: Dictionary = farming.claim_starter_pack()
		if not bool(starter_pack.get("ok", false)):
			push_error("Could not initialize the M5 feed item for the visual interaction.")
			_failures += 1
		else:
			var animal: FarmAnimal = animals[0]
			animal.set_process(false)
			animal.set_physics_process(false)
			var animal_local: Vector3 = island.to_local(animal.global_position)
			var player_local: Vector3 = animal_local + Vector3(-2.0, 0.0, -2.2)
			player_local.y = island.get_surface_height(player_local.x, player_local.z) + 0.12
			player.global_position = island.to_global(player_local)
			player.velocity = Vector3.ZERO
			await _wait_frames(3)
			if not animal.is_interaction_available(player):
				push_error("The visual player fixture is not in Mossback interaction range.")
				_failures += 1
			else:
				var camera_manager: CameraManager = player.camera_manager
				camera_manager.camera_distance = 1.4
				camera_manager.set_camera_mode(CameraManager.CameraMode.THIRD_PERSON)
				await process_frame
				camera_manager.set_process(false)
				camera_manager.camera.global_position = (
					animal.global_position + Vector3(4.8, 4.2, -6.0)
				)
				camera_manager.camera.look_at(
					animal.global_position + Vector3.UP * 0.55, Vector3.UP
				)
				camera_manager.camera.current = true
				var prompt: String = animal.get_interaction_prompt(player)
				hud.set_interaction_prompt(prompt)
				var interaction: Dictionary = animal.execute_interaction(player)
				if not bool(interaction.get("ok", false)):
					push_error(
						(
							"The Mossback feed interaction failed: "
							+ str(interaction.get("error", "unknown error"))
						)
					)
					_failures += 1
				else:
					hud.show_feedback(
						str(interaction.get("feedback", "Mossback interaction complete."))
					)
					await _wait_frames(3)
					var animal_capture_succeeded: bool = await _save_viewport_png(
						output_dir.path_join("m5-animal-interaction.png")
					)
					if not animal_capture_succeeded:
						_failures += 1

	if _failures == 0:
		print("M5 farming-panel and animal-interaction screenshots captured.")
		quit(0)
	else:
		push_error("M5 visual screenshot capture failures: %d" % _failures)
		quit(1)


func _wait_frames(count: int) -> void:
	for _frame_index in range(count):
		await process_frame
		await physics_frame


func _save_viewport_png(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image.is_empty():
		push_error("Rendered viewport image was empty for: " + path)
		return false
	var error: Error = image.save_png(path)
	if error != OK:
		push_error("Could not save rendered screenshot %s (error %d)." % [path, error])
		return false
	print("Saved visual screenshot: " + path)
	return true
