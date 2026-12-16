extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/bootstrap/main.tscn")
const SOLAR_ID: StringName = EnergyContract.SOLAR_PANEL_BUILDING_ID
const BATTERY_ID: StringName = EnergyContract.BATTERY_BUILDING_ID
const WORKBENCH_ID: StringName = EnergyContract.SMART_WORKBENCH_BUILDING_ID

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_capture_energy_panel")


func _capture_energy_panel() -> void:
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
	var world_manager: WorldManager = game.get_node_or_null("WorldManager") as WorldManager
	var hud: FoundationHUD = game.get_node_or_null("HUD") as FoundationHUD
	var island: IslandScene = world_manager.get_active_island() if world_manager != null else null
	if hud == null or island == null or island.get_energy_runtime() == null:
		push_error("The live M6 world, energy runtime, or HUD was not initialized.")
		quit(1)
		return
	var catalog := BuildingCatalog.new()
	if not catalog.load_default_definitions():
		push_error("The renewable construction catalogue could not load for screenshot setup.")
		quit(1)
		return
	var workbench_definition: BuildingDefinition = catalog.get_definition(WORKBENCH_ID)
	var workbench_position: Dictionary = _find_valid_position(
		island, workbench_definition, Vector2(3.0, 4.0)
	)
	var workbench_id: StringName = _place_structure(island, WORKBENCH_ID, workbench_position)
	var solar_definition: BuildingDefinition = catalog.get_definition(SOLAR_ID)
	var solar_position: Dictionary = _find_valid_position(
		island, solar_definition, Vector2(7.0, 4.0)
	)
	var solar_id: StringName = _place_structure(island, SOLAR_ID, solar_position)
	var battery_definition: BuildingDefinition = catalog.get_definition(BATTERY_ID)
	var battery_position: Dictionary = _find_valid_position(
		island, battery_definition, Vector2(7.0, 7.0)
	)
	var battery_id: StringName = _place_structure(island, BATTERY_ID, battery_position)
	if str(workbench_id).is_empty() or str(solar_id).is_empty() or str(battery_id).is_empty():
		push_error("Renewable screenshot structures could not be placed in the authored island.")
		quit(1)
		return
	var runtime: IslandEnergyRuntime = island.get_energy_runtime()
	runtime.refresh_network_state()
	hud.update_energy_state(runtime.get_current_state())
	hud.show_energy_panel(true)
	await _wait_frames(3)
	var panel: EnergyManagementPanel = hud._energy_panel
	if (
		panel == null
		or not panel.visible
		or not panel.get_devices_text().contains("Solar Panel")
		or not panel.get_devices_text().contains("Smart Workbench")
	):
		push_error("The live energy panel did not display the renewable fixture state.")
		_failures += 1
	else:
		var image_path: String = output_dir.path_join("m6-energy-panel.png")
		if not await _save_viewport_png(image_path):
			_failures += 1
	if _failures == 0:
		print("M6 live energy-management screenshot captured.")
	else:
		push_error("M6 energy screenshot capture failures: %d" % _failures)
	game.queue_free()
	quit(_failures)


func _find_valid_position(
	island: IslandScene, building: BuildingDefinition, preferred: Vector2
) -> Dictionary:
	if building == null:
		return {"ok": false, "error": "Building definition is missing."}
	for ring in range(0, 25):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				var position := Vector3(x, island.get_surface_height(x, z), z)
				var validation: Dictionary = island.can_place_structure(building, position, 0)
				if bool(validation.get("ok", false)):
					return {"ok": true, "position": position}
	return {"ok": false, "error": "No valid fixture position was found."}


func _place_structure(
	island: IslandScene, building_id: StringName, placement: Dictionary
) -> StringName:
	if not bool(placement.get("ok", false)):
		return &""
	var structure_id: StringName = island.allocate_structure_id()
	var result: Dictionary = island.place_structure(
		building_id, structure_id, placement["position"], 0, &"free"
	)
	return structure_id if bool(result.get("ok", false)) else &""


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
		push_error("Could not save M6 energy screenshot (error %d)." % error)
		return false
	print("Saved visual screenshot: " + path)
	return true
