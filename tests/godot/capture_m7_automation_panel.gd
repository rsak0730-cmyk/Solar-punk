extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/bootstrap/main.tscn")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_capture_automation_panel")


func _capture_automation_panel() -> void:
	var output_dir: String = OS.get_environment("SOLARWORLD_VISUAL_OUTPUT_DIR")
	if output_dir.is_empty():
		push_error("SOLARWORLD_VISUAL_OUTPUT_DIR must point to the screenshot output directory.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Could not create automation screenshot directory: " + output_dir)
		quit(1)
		return
	var game: Node = MAIN_SCENE.instantiate()
	root.add_child(game)
	await _wait_frames(8)
	var world_manager: WorldManager = game.get_node_or_null("WorldManager") as WorldManager
	var hud: FoundationHUD = game.get_node_or_null("HUD") as FoundationHUD
	var island: IslandScene = world_manager.get_active_island() if world_manager != null else null
	var runtime: IslandAutomationRuntime = (
		island.get_automation_runtime() if island != null else null
	)
	var energy: IslandEnergyRuntime = island.get_energy_runtime() if island != null else null
	if (
		not is_instance_valid(hud)
		or not is_instance_valid(runtime)
		or not is_instance_valid(energy)
	):
		push_error(
			"M7 screenshot could not initialize the live island, HUD, and automation services."
		)
		quit(1)
		return
	var catalog := BuildingCatalog.new()
	if not catalog.load_default_definitions():
		push_error("M7 screenshot could not load the original building definitions.")
		quit(1)
		return
	var sources: Array[HarvestableResourceNode] = island.get_resource_nodes()
	if sources.is_empty():
		push_error("M7 screenshot needs an authored finite resource source.")
		quit(1)
		return
	var source: HarvestableResourceNode = sources[0]
	var solar_panel_id: StringName = _place_structure(
		island,
		catalog,
		EnergyContract.SOLAR_PANEL_BUILDING_ID,
		Vector2(source.position.x + 3.0, source.position.z + 4.0)
	)
	if solar_panel_id == &"":
		push_error("M7 screenshot could not place a local solar generator.")
		quit(1)
		return
	var solar_panel: PlacedStructure = island.get_placed_structure(solar_panel_id)
	var drone_id: StringName = _place_structure(
		island,
		catalog,
		AutomationContract.TRANSPORT_DRONE_BUILDING_ID,
		Vector2(source.position.x + 3.0, source.position.z),
		Vector2(source.position.x, source.position.z),
		23.0,
		Vector2(solar_panel.position.x, solar_panel.position.z),
		11.5
	)
	if drone_id == &"":
		push_error("M7 screenshot could not place a powered transport drone near its source.")
		quit(1)
		return
	var drone: PlacedStructure = island.get_placed_structure(drone_id)
	var depot_id: StringName = _place_structure(
		island,
		catalog,
		AutomationContract.RESOURCE_DEPOT_BUILDING_ID,
		Vector2(source.position.x + 7.0, source.position.z),
		Vector2(drone.position.x, drone.position.z),
		23.0
	)
	if depot_id == &"":
		push_error("M7 screenshot could not place the drone's Resource Depot.")
		quit(1)
		return
	energy.refresh_network_state()
	var configured: Dictionary = runtime.configure_job(
		drone_id, source.stable_id, depot_id, &"", 1.0, 3
	)
	if not bool(configured.get("ok", false)):
		push_error("M7 screenshot could not configure the drone route.")
		quit(1)
		return
	runtime.set_device_enabled(drone_id, true)
	for _tick in range(8):
		energy.simulate(1.0)
		runtime.simulate(1.0)
		var job: Dictionary = runtime.get_job(drone_id)
		if StringName(str(job.get("phase", ""))) == AutomationContract.PHASE_TO_DESTINATION:
			break
	if not energy.is_structure_powered(drone_id):
		push_error("M7 screenshot fixture did not power its drone from local solar generation.")
		quit(1)
		return
	var panel: AutomationManagementPanel = hud.get_automation_panel()
	if not is_instance_valid(panel):
		push_error("M7 screenshot could not find the Automation management panel.")
		quit(1)
		return
	panel.update_state(runtime.get_current_state())
	panel.set_panel_open(true, drone_id)
	await _wait_frames(4)
	if not panel.visible or panel.get_status_text().is_empty():
		push_error("M7 Automation panel did not show a live device status.")
		_failures += 1
	else:
		await _set_window_size(Vector2i(1280, 720))
		if not _panel_fits_viewport(panel):
			push_error("Desktop Automation panel extends outside the viewport.")
			_failures += 1
		elif not _validate_panel_layout(panel, hud, false):
			_failures += 1
		elif not await _save_viewport_png(output_dir.path_join("m7-automation-panel-desktop.png")):
			_failures += 1
		await _set_window_size(Vector2i(640, 480))
		if not _panel_fits_viewport(panel):
			push_error("Compact Automation panel extends outside the viewport.")
			_failures += 1
		elif not _validate_panel_layout(panel, hud, true):
			_failures += 1
		elif not await _save_viewport_png(output_dir.path_join("m7-automation-panel-compact.png")):
			_failures += 1
	if _failures == 0:
		print("M7 live Automation panel screenshots captured at desktop and compact sizes.")
	else:
		push_error("M7 Automation panel screenshot failures: %d." % _failures)
	game.queue_free()
	quit(_failures)


func _place_structure(
	island: IslandScene,
	catalog: BuildingCatalog,
	building_id: StringName,
	preferred: Vector2,
	first_anchor: Vector2 = Vector2.ZERO,
	first_range: float = -1.0,
	second_anchor: Vector2 = Vector2.ZERO,
	second_range: float = -1.0
) -> StringName:
	var building: BuildingDefinition = catalog.get_definition(building_id)
	if building == null:
		return &""
	for ring in range(0, 33):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				var horizontal_position := Vector2(x, z)
				if (
					first_range >= 0.0
					and horizontal_position.distance_to(first_anchor) > first_range
				):
					continue
				if (
					second_range >= 0.0
					and horizontal_position.distance_to(second_anchor) > second_range
				):
					continue
				var position := Vector3(x, island.get_surface_height(x, z), z)
				if not bool(island.can_place_structure(building, position, 0).get("ok", false)):
					continue
				var structure_id: StringName = island.allocate_structure_id()
				var result: Dictionary = island.place_structure(
					building_id, structure_id, position, 0, &"free"
				)
				return structure_id if bool(result.get("ok", false)) else &""
	return &""


func _panel_fits_viewport(panel: Control) -> bool:
	var rect: Rect2 = panel.get_global_rect()
	var viewport_size: Vector2 = root.get_viewport().get_visible_rect().size
	var fits: bool = (
		panel.visible
		and rect.position.x >= -0.5
		and rect.position.y >= -0.5
		and rect.end.x <= viewport_size.x + 0.5
		and rect.end.y <= viewport_size.y + 0.5
	)
	if not fits:
		push_error(
			(
				"Automation panel bounds %s exceed viewport %s (window %s)."
				% [str(rect), str(viewport_size), str(DisplayServer.window_get_size())]
			)
		)
	return fits


func _validate_panel_layout(
	panel: AutomationManagementPanel, hud: FoundationHUD, compact: bool
) -> bool:
	if not is_equal_approx(panel.get_effective_font_pixel_size(), 16.0):
		push_error(
			(
				"Automation panel text should render at 16 px; got %.1f px."
				% panel.get_effective_font_pixel_size()
			)
		)
		return false
	if panel._compact_layout != compact:
		push_error("Automation panel did not apply the expected responsive layout.")
		return false
	if panel._scroll_container.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_AUTO:
		push_error("Automation panel content must remain accessible by vertical scrolling.")
		return false
	var expected_columns: int = 1 if compact else 2
	if (
		panel._task_actions.columns != expected_columns
		or panel._depot_actions.columns != expected_columns
	):
		push_error("Automation action buttons do not match the responsive column layout.")
		return false
	if not panel._configure_button.visible or not panel._toggle_button.visible:
		push_error("Automation route and task controls should remain visible for a drone.")
		return false
	if not panel._scroll_container.get_global_rect().has_point(
		panel._close_button.get_global_rect().get_center()
	):
		push_error("Automation panel close control falls outside its scrollable content area.")
		return false
	if compact:
		var launcher_rect: Rect2 = hud._automation_button.get_global_rect()
		var foundation_rect: Rect2 = hud._foundation_panel.get_global_rect()
		if (
			launcher_rect.size.y < 48.0
			or launcher_rect.position.x < foundation_rect.position.x - 0.5
			or launcher_rect.position.y < foundation_rect.position.y - 0.5
			or launcher_rect.end.x > foundation_rect.end.x + 0.5
			or launcher_rect.end.y > foundation_rect.end.y + 0.5
		):
			push_error(
				"Compact Automation HUD launcher is clipped or below its 48-unit target height."
			)
			return false
	if panel.get_global_rect().intersects(hud._foundation_panel.get_global_rect()):
		push_error("Automation panel overlaps the Foundation HUD panel.")
		return false
	var scroll_rect: Rect2 = panel._scroll_container.get_global_rect()
	if compact:
		for control in [
			panel._device_option,
			panel._source_option,
			panel._destination_option,
			panel._filter_option,
			panel._interval_spin,
			panel._configure_button,
			panel._toggle_button,
		]:
			var control_rect: Rect2 = control.get_global_rect()
			if (
				control_rect.position.y < scroll_rect.position.y - 0.5
				or control_rect.end.y > scroll_rect.end.y + 0.5
			):
				push_error("Compact route control is not initially visible: " + control.name)
				return false
	var content_controls: Array[Control] = [
		panel._title_label,
		panel._close_button,
		panel._overview_label,
		panel._device_prompt_label,
		panel._device_option,
		panel._status_label,
		panel._source_option,
		panel._destination_option,
		panel._filter_option,
		panel._interval_spin,
		panel._priority_spin,
		panel._configure_button,
		panel._toggle_button,
		panel._clear_button,
		panel._store_button,
		panel._withdraw_button,
	]
	for control in content_controls:
		if not is_instance_valid(control) or not control.visible:
			continue
		var control_rect: Rect2 = control.get_global_rect()
		if (
			control_rect.position.x < scroll_rect.position.x - 0.5
			or control_rect.end.x > scroll_rect.end.x + 0.5
		):
			push_error("Automation control extends outside the scroll viewport: " + control.name)
			return false
		if compact and (control is BaseButton or control is OptionButton or control is SpinBox):
			if control_rect.size.x < 48.0 or control_rect.size.y < 48.0:
				push_error(
					"Compact Automation touch target is smaller than 48 units: " + control.name
				)
				return false
	return _container_children_do_not_overlap(panel._layout)


func _container_children_do_not_overlap(container: Container) -> bool:
	var visible_children: Array[Control] = []
	for child in container.get_children():
		if child is Control and (child as Control).visible:
			visible_children.append(child as Control)
	for first_index in range(visible_children.size()):
		for second_index in range(first_index + 1, visible_children.size()):
			var first_rect: Rect2 = visible_children[first_index].get_global_rect()
			var second_rect: Rect2 = visible_children[second_index].get_global_rect()
			var overlap: Rect2 = first_rect.intersection(second_rect)
			if overlap.size.x > 0.5 and overlap.size.y > 0.5:
				push_error(
					(
						"Automation controls overlap: %s and %s."
						% [visible_children[first_index].name, visible_children[second_index].name]
					)
				)
				return false
	for child in visible_children:
		if child is Container and not _container_children_do_not_overlap(child as Container):
			return false
	return true


func _save_viewport_png(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image.is_empty():
		push_error("Rendered Automation viewport image was empty for: " + path)
		return false
	var error: Error = image.save_png(path)
	if error != OK:
		push_error("Could not save M7 Automation screenshot (error %d)." % error)
		return false
	print("Saved visual screenshot: " + path)
	return true


func _set_window_size(size: Vector2i) -> void:
	root.size = size
	await _wait_frames(3)


func _wait_frames(count: int) -> void:
	for _frame_index in range(count):
		await process_frame
		await physics_frame
