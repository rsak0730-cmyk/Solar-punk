extends Node3D

const ACTIVE_SAVE_SLOT: int = 1
const DIRTY_CHECK_INTERVAL_SECONDS: float = 0.75
const AUTOMATION_UI_REFRESH_INTERVAL_SECONDS: float = 0.35

var _dirty_check_elapsed: float = 0.0
var _automation_ui_refresh_elapsed: float = 0.0
var _last_recorded_position: Vector3 = Vector3.ZERO
var _last_recorded_camera: Dictionary = {}
var _save_manager: Node
var _construction_system: ConstructionSystem
var _crafting_system: CraftingSystem
var _farming_system: FarmingSystem
var _animal_system: AnimalSystem
var _energy_runtime: IslandEnergyRuntime
var _automation_runtime: IslandAutomationRuntime
var _sun: DirectionalLight3D
var _world_environment: WorldEnvironment
var _active_craft_station_id: StringName = &"hand"

@onready var _player: PlayerController = $Player
@onready var _hud: FoundationHUD = $HUD
@onready var _world_manager: WorldManager = $WorldManager


func _ready() -> void:
	_save_manager = get_node_or_null("/root/SaveManager")
	if not is_instance_valid(_save_manager):
		push_error("AppBootstrap requires the local SaveManager autoload.")
		return
	_setup_building_and_crafting()
	_setup_farming_and_animals()
	_setup_energy_management()
	_setup_automation_management()
	_sun = get_node_or_null("Sun") as DirectionalLight3D
	_world_environment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	_hud.manual_save_requested.connect(_save_now)
	if _save_manager.has_signal("save_completed"):
		_save_manager.connect("save_completed", Callable(self, "_on_save_completed"))
	if _save_manager.has_signal("save_failed"):
		_save_manager.connect("save_failed", Callable(self, "_on_save_failed"))
	if _save_manager.has_signal("save_recovered"):
		_save_manager.connect("save_recovered", Callable(self, "_on_save_recovered"))
	_world_manager.world_state_changed.connect(Callable(_save_manager, "mark_dirty"))
	_world_manager.active_island_changed.connect(_on_active_island_changed)
	_save_manager.call("set_active_slot", ACTIVE_SAVE_SLOT)
	_world_manager.place_player_at_active_spawn(_player)
	_on_active_island_changed(_world_manager.get_active_island_id())
	var load_result: Dictionary = _save_manager.call("load_slot", ACTIVE_SAVE_SLOT)
	if bool(load_result.get("ok", false)):
		_restore_snapshot(load_result.get("data", {}))
		if bool(load_result.get("recovered_from_backup", false)):
			_hud.show_notice("Recovered the previous verified save. Save again to replace it.")
	elif not bool(load_result.get("missing", false)):
		_hud.show_notice(
			"Save could not be loaded: %s" % str(load_result.get("error", "unknown error"))
		)
	else:
		_hud.show_notice("Foundation preview ready. F5 or Save writes slot 1 locally.")
	_save_manager.call("set_snapshot_provider", Callable(self, "_capture_snapshot"))
	_player.inventory.inventory_changed.connect(_on_inventory_changed)
	_save_manager.call("set_autosave_interval", 60.0)
	_save_manager.call("set_autosave_enabled", true)
	_record_current_state()


func _setup_building_and_crafting() -> void:
	_construction_system = ConstructionSystem.new()
	_construction_system.name = "ConstructionSystem"
	add_child(_construction_system)
	if not _construction_system.configure(_player, _world_manager):
		_hud.show_notice("Building definitions could not be loaded; construction is disabled.")
		return
	_crafting_system = CraftingSystem.new()
	_crafting_system.name = "CraftingSystem"
	add_child(_crafting_system)
	_crafting_system.set_station_power_check(Callable(self, "_is_station_powered"))
	_hud.set_available_buildings(_construction_system.get_buildings())
	_hud.build_requested.connect(_on_build_requested)
	_player.build_mode_requested.connect(_on_build_requested)
	_hud.craft_requested.connect(_on_craft_requested)
	_player.craft_requested.connect(_on_craft_requested)
	_hud.building_selected.connect(_construction_system.select_building)
	_hud.placement_mode_selected.connect(_construction_system.set_placement_mode)
	_hud.rotate_requested.connect(_construction_system.rotate_selected)
	_hud.placement_confirm_requested.connect(_on_placement_confirm_requested)
	_hud.dismantle_mode_toggled.connect(_construction_system.set_dismantle_mode)
	_hud.dismantle_confirm_requested.connect(_on_dismantle_confirm_requested)
	_hud.build_cancel_requested.connect(_construction_system.cancel_build_mode)
	_hud.recipe_selected.connect(_on_recipe_selected)
	_hud.craft_confirm_requested.connect(_on_craft_confirm_requested)
	_hud.craft_cancel_requested.connect(_on_craft_cancel_requested)
	_hud.craft_station_requested.connect(_on_craft_station_requested)
	_construction_system.build_mode_changed.connect(_hud.show_build_panel)
	_construction_system.construction_state_changed.connect(_hud.update_construction_state)
	_construction_system.action_completed.connect(_hud.show_feedback)


func _setup_farming_and_animals() -> void:
	_farming_system = FarmingSystem.new()
	_farming_system.name = "FarmingSystem"
	add_child(_farming_system)
	if not _farming_system.configure(_player, _world_manager):
		_hud.show_notice("Farm definitions or inventory items could not be loaded.")
		return
	_animal_system = AnimalSystem.new()
	_animal_system.name = "AnimalSystem"
	add_child(_animal_system)
	if not _animal_system.configure(_player, _world_manager):
		_hud.show_notice("Animal services could not be loaded; farming remains available.")
		_animal_system = null
	_hud.set_farming_options(
		_farming_system.get_crops(),
		_farming_system.get_soils(),
		_farming_system.selected_crop_id,
		_farming_system.selected_soil_id
	)
	_farming_system.farm_state_changed.connect(_hud.update_farming_state)
	_farming_system.action_completed.connect(_hud.show_feedback)
	_hud.update_farming_state(_farming_system.get_current_state())
	_hud.farm_panel_toggled.connect(_on_farm_panel_toggled)
	_player.farm_panel_requested.connect(_hud.toggle_farm_panel)
	_hud.farm_crop_selected.connect(_farming_system.set_selected_crop)
	_hud.farm_soil_selected.connect(_farming_system.set_selected_soil)
	_hud.farm_prepare_requested.connect(_on_farm_prepare_requested)
	_hud.farm_plant_requested.connect(_on_farm_plant_requested)
	_hud.farm_water_requested.connect(_on_farm_water_requested)
	_hud.farm_remove_crop_requested.connect(_on_farm_remove_crop_requested)
	_hud.farm_remove_plot_requested.connect(_on_farm_remove_plot_requested)
	_hud.farm_starter_pack_requested.connect(_on_farm_starter_pack_requested)
	_hud.farm_store_requested.connect(_on_farm_store_requested)
	_hud.farm_withdraw_requested.connect(_on_farm_withdraw_requested)
	_hud.animal_invite_requested.connect(_on_animal_invite_requested)


func _setup_energy_management() -> void:
	_hud.energy_panel_toggled.connect(_on_energy_panel_toggled)
	_hud.energy_visualization_toggled.connect(_on_energy_visualization_toggled)
	_bind_active_energy_runtime()


func _setup_automation_management() -> void:
	var panel: AutomationManagementPanel = _hud.get_automation_panel()
	panel.panel_toggled.connect(_on_automation_panel_toggled)
	panel.configure_job_requested.connect(_on_automation_job_configure_requested)
	panel.device_enabled_requested.connect(_on_automation_device_enabled_requested)
	panel.clear_job_requested.connect(_on_automation_job_clear_requested)
	panel.depot_store_requested.connect(_on_automation_depot_store_requested)
	panel.depot_withdraw_requested.connect(_on_automation_depot_withdraw_requested)
	_bind_active_automation_runtime()


func _bind_active_energy_runtime() -> void:
	if is_instance_valid(_energy_runtime):
		var previous_callback: Callable = Callable(self, "_on_energy_state_changed")
		if _energy_runtime.energy_state_changed.is_connected(previous_callback):
			_energy_runtime.energy_state_changed.disconnect(previous_callback)
	var island: IslandScene = _world_manager.get_active_island()
	_energy_runtime = island.get_energy_runtime() if island != null else null
	if not is_instance_valid(_energy_runtime):
		_hud.update_energy_state({})
		return
	var callback: Callable = Callable(self, "_on_energy_state_changed")
	if not _energy_runtime.energy_state_changed.is_connected(callback):
		_energy_runtime.energy_state_changed.connect(callback)
	_hud.update_energy_state(_energy_runtime.get_current_state())
	_apply_environment_presentation(_energy_runtime.get_current_state())


func _on_energy_state_changed(state: Dictionary) -> void:
	_hud.update_energy_state(state)
	_apply_environment_presentation(state)


func _bind_active_automation_runtime() -> void:
	if is_instance_valid(_automation_runtime):
		var previous_callback: Callable = Callable(self, "_on_automation_state_changed")
		if _automation_runtime.automation_state_changed.is_connected(previous_callback):
			_automation_runtime.automation_state_changed.disconnect(previous_callback)
	var island: IslandScene = _world_manager.get_active_island()
	_automation_runtime = island.get_automation_runtime() if island != null else null
	if not is_instance_valid(_automation_runtime):
		_hud.update_automation_state({})
		return
	var callback: Callable = Callable(self, "_on_automation_state_changed")
	if not _automation_runtime.automation_state_changed.is_connected(callback):
		_automation_runtime.automation_state_changed.connect(callback)
	_hud.update_automation_state(_automation_runtime.get_current_state())


func _on_automation_state_changed(state: Dictionary) -> void:
	_hud.update_automation_state(state)


func _on_automation_panel_toggled(opened: bool) -> void:
	if not opened:
		return
	if is_instance_valid(_construction_system):
		_construction_system.cancel_build_mode()
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()
	_hud.show_farm_panel(false)
	_hud.show_energy_panel(false)
	_hud.hide_crafting_panel()
	if is_instance_valid(_automation_runtime):
		_hud.update_automation_state(_automation_runtime.get_current_state())


func _on_automation_job_configure_requested(
	device_id: StringName,
	source_id: StringName,
	destination_id: StringName,
	filter_item_id: StringName,
	interval_seconds: float,
	priority: int
) -> void:
	if not is_instance_valid(_automation_runtime):
		_hud.show_feedback("Automation is unavailable on this island.")
		return
	var result: Dictionary = _automation_runtime.configure_job(
		device_id, source_id, destination_id, filter_item_id, interval_seconds, priority
	)
	_handle_automation_result(result, "Route and schedule saved.")


func _on_automation_device_enabled_requested(device_id: StringName, enabled: bool) -> void:
	if not is_instance_valid(_automation_runtime):
		_hud.show_feedback("Automation is unavailable on this island.")
		return
	var result: Dictionary = _automation_runtime.set_device_enabled(device_id, enabled)
	_handle_automation_result(result, "Automation task updated.")


func _on_automation_job_clear_requested(device_id: StringName) -> void:
	if not is_instance_valid(_automation_runtime):
		_hud.show_feedback("Automation is unavailable on this island.")
		return
	var result: Dictionary = _automation_runtime.clear_job(device_id)
	_handle_automation_result(result, "Automation task cleared.")


func _on_automation_depot_store_requested(depot_id: StringName) -> void:
	if not is_instance_valid(_automation_runtime):
		_hud.show_feedback("Automation is unavailable on this island.")
		return
	var result: Dictionary = _automation_runtime.transfer_player_items_to_depot(depot_id)
	_handle_automation_result(result, "Pack items moved into the Resource Depot.")


func _on_automation_depot_withdraw_requested(depot_id: StringName) -> void:
	if not is_instance_valid(_automation_runtime):
		_hud.show_feedback("Automation is unavailable on this island.")
		return
	var result: Dictionary = _automation_runtime.transfer_depot_items_to_player(depot_id)
	_handle_automation_result(result, "Depot items moved into your pack.")


func _handle_automation_result(result: Dictionary, success_message: String) -> void:
	if not bool(result.get("ok", false)):
		_hud.show_feedback(str(result.get("error", "Automation request failed.")))
		return
	_hud.show_feedback(str(result.get("feedback", success_message)))
	if is_instance_valid(_automation_runtime):
		_hud.update_automation_state(_automation_runtime.get_current_state())


func _on_energy_panel_toggled(opened: bool) -> void:
	if not opened:
		if is_instance_valid(_energy_runtime):
			_energy_runtime.set_visualization_enabled(false)
		return
	if is_instance_valid(_construction_system):
		_construction_system.cancel_build_mode()
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()
	if is_instance_valid(_hud):
		_hud.show_farm_panel(false)
	_hud.hide_crafting_panel()


func _on_energy_visualization_toggled(enabled: bool) -> void:
	if is_instance_valid(_energy_runtime):
		_energy_runtime.set_visualization_enabled(enabled)


func _is_station_powered(station_id: StringName) -> bool:
	return (
		is_instance_valid(_construction_system)
		and _construction_system.is_nearby_station_powered(station_id)
	)


func _apply_environment_presentation(state: Dictionary) -> void:
	if state.is_empty():
		return
	var daylight: float = clampf(float(state.get("sunlight_factor", 0.0)), 0.0, 1.0)
	if is_instance_valid(_sun):
		var hour: float = float(state.get("time_of_day_hours", 12.0))
		var day_progress: float = clampf((hour - 6.0) / 12.0, 0.0, 1.0)
		_sun.rotation_degrees = Vector3(lerpf(0.0, -180.0, day_progress), -31.0, 0.0)
		_sun.light_energy = 0.04 + daylight * 1.05
		_sun.visible = daylight > 0.01
	if is_instance_valid(_world_environment) and _world_environment.environment != null:
		var weather_id: StringName = StringName(str(state.get("weather_id", "clear")))
		var weather_light: float = 1.0
		var fog_scale: float = 1.0
		match weather_id:
			EnergyContract.WEATHER_CLOUDY:
				weather_light = 0.82
				fog_scale = 1.10
			EnergyContract.WEATHER_RAIN:
				weather_light = 0.68
				fog_scale = 1.25
			EnergyContract.WEATHER_STORM:
				weather_light = 0.52
				fog_scale = 1.45
		_world_environment.environment.ambient_light_energy = 0.18 + daylight * 0.60 * weather_light
		_world_environment.environment.fog_density = 0.0011 * fog_scale


func _on_farm_panel_toggled(opened: bool) -> void:
	if is_instance_valid(_farming_system):
		_farming_system.set_panel_open(opened)
	if not opened:
		return
	if is_instance_valid(_construction_system):
		_construction_system.cancel_build_mode()
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()
	if is_instance_valid(_hud):
		_hud.hide_crafting_panel()


func _handle_farm_result(result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		var feedback: String = str(result.get("feedback", result.get("message", "")))
		if not feedback.is_empty():
			_hud.show_feedback(feedback)
		return
	_hud.show_feedback(str(result.get("error", "Farm action could not be completed.")))


func _on_farm_prepare_requested() -> void:
	_handle_farm_result(_farming_system.prepare_plot_at_aim())


func _on_farm_plant_requested() -> void:
	_handle_farm_result(_farming_system.plant_selected_crop())


func _on_farm_water_requested() -> void:
	_handle_farm_result(_farming_system.water_target_plot())


func _on_farm_remove_crop_requested() -> void:
	_handle_farm_result(_farming_system.remove_crop())


func _on_farm_remove_plot_requested() -> void:
	_handle_farm_result(_farming_system.remove_plot())


func _on_farm_starter_pack_requested() -> void:
	_handle_farm_result(_farming_system.claim_starter_pack())


func _on_farm_store_requested() -> void:
	_handle_farm_result(_farming_system.deposit_farm_items())


func _on_farm_withdraw_requested() -> void:
	_handle_farm_result(_farming_system.withdraw_farm_items())


func _on_animal_invite_requested(species_id: StringName) -> void:
	if not is_instance_valid(_animal_system):
		_hud.show_feedback("Animal services are unavailable.")
		return
	_handle_farm_result(_animal_system.invite_near_player(species_id))


func _process(delta: float) -> void:
	_automation_ui_refresh_elapsed += delta
	if _automation_ui_refresh_elapsed >= AUTOMATION_UI_REFRESH_INTERVAL_SECONDS:
		_automation_ui_refresh_elapsed = 0.0
		if (
			is_instance_valid(_automation_runtime)
			and is_instance_valid(_hud)
			and _hud.is_automation_panel_open()
		):
			_hud.update_automation_state(_automation_runtime.get_current_state())
	_dirty_check_elapsed += delta
	if _dirty_check_elapsed < DIRTY_CHECK_INTERVAL_SECONDS:
		return
	_dirty_check_elapsed = 0.0
	var camera_state: Dictionary = _player.camera_manager.get_camera_state()
	var position_changed: bool = (
		_player.global_position.distance_squared_to(_last_recorded_position) > 0.04
	)
	var camera_changed: bool = (
		(
			absf(float(camera_state.get("yaw", 0.0)) - float(_last_recorded_camera.get("yaw", 0.0)))
			> 0.04
		)
		or (
			absf(
				(
					float(camera_state.get("pitch", 0.0))
					- float(_last_recorded_camera.get("pitch", 0.0))
				)
			)
			> 0.04
		)
		or str(camera_state.get("mode", "")) != str(_last_recorded_camera.get("mode", ""))
	)
	if (position_changed or camera_changed) and is_instance_valid(_save_manager):
		_save_manager.call("mark_dirty")
		_record_current_state()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("farm_panel") and not (event is InputEventKey and event.echo):
		_hud.toggle_farm_panel()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("energy_panel") and not (event is InputEventKey and event.echo):
		_hud.toggle_energy_panel()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("automation_panel") and not (event is InputEventKey and event.echo):
		_hud.toggle_automation_panel()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("manual_save") and not (event is InputEventKey and event.echo):
		_save_now()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_instance_valid(_save_manager) and bool(_save_manager.get("has_unsaved_changes")):
			_save_now()


func _capture_snapshot() -> Dictionary:
	var player_position: Vector3 = _player.global_position
	return {
		"schema": 3,
		"scene_id": "solarworld.solstice_reach",
		"world": _world_manager.serialize_state(),
		"player":
		{
			"position": [player_position.x, player_position.y, player_position.z],
			"camera": _player.camera_manager.get_camera_state(),
		},
		"inventory": _player.inventory.serialize_state(),
	}


func _restore_snapshot(data: Variant) -> void:
	if not data is Dictionary:
		return
	var has_world_state: bool = data.has("world")
	var world_data: Variant = data.get("world", null)
	if has_world_state and not _world_manager.can_restore_state(world_data):
		_hud.show_notice(
			"World save did not match this build; no saved gameplay state was applied."
		)
		return
	var has_inventory_state: bool = data.has("inventory")
	var inventory_data: Variant = data.get("inventory", null)
	if has_inventory_state and not _player.inventory.can_restore_state(inventory_data):
		_hud.show_notice("Saved inventory was invalid; no saved gameplay state was applied.")
		return
	if has_world_state and not _world_manager.restore_state(world_data):
		_hud.show_notice("World save could not be restored; no saved gameplay state was applied.")
		return
	if has_inventory_state:
		var inventory_result: Dictionary = _player.inventory.restore_state(inventory_data)
		if not bool(inventory_result.get("ok", false)):
			_hud.show_notice(
				(
					"Saved inventory could not be restored: %s"
					% str(inventory_result.get("error", "invalid data"))
				)
			)
			return
	else:
		# Pre-M3 saves have no inventory/resource payload; load their authored defaults.
		_player.inventory.reset_to_defaults()
	_world_manager.place_player_at_active_spawn(_player)
	var player_data: Variant = data.get("player", {})
	if not player_data is Dictionary:
		return
	var raw_position: Variant = player_data.get("position", [])
	if raw_position is Array and raw_position.size() == 3:
		if (
			_is_number(raw_position[0])
			and _is_number(raw_position[1])
			and _is_number(raw_position[2])
		):
			var candidate_position := Vector3(
				float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
			)
			if _world_manager.is_position_within_active_island(candidate_position):
				_player.global_position = candidate_position
				_player.velocity = Vector3.ZERO
	var camera_data: Variant = player_data.get("camera", {})
	if camera_data is Dictionary:
		_player.camera_manager.restore_camera_state(camera_data)


func _on_build_requested() -> void:
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()
	_hud.hide_crafting_panel()
	if is_instance_valid(_construction_system):
		_construction_system.toggle_build_mode()


func _on_craft_requested() -> void:
	if not is_instance_valid(_crafting_system) or not is_instance_valid(_construction_system):
		_hud.show_notice("Crafting services are unavailable.")
		return
	if _construction_system.is_build_mode_active:
		_construction_system.cancel_build_mode()
	_open_crafting_panel(_construction_system.get_nearby_station_id())


func _on_craft_station_requested(station_id: StringName) -> void:
	if not is_instance_valid(_crafting_system) or not is_instance_valid(_construction_system):
		return
	if _construction_system.get_nearby_station_id() != station_id:
		_hud.show_notice("Move closer to the workbench to use it.")
		return
	if _construction_system.is_build_mode_active:
		_construction_system.cancel_build_mode()
	_open_crafting_panel(station_id)


func _open_crafting_panel(station_id: StringName) -> void:
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()
	_active_craft_station_id = station_id
	var recipes: Array[RecipeDefinition] = _crafting_system.get_available_recipes(station_id)
	_hud.show_crafting_panel(station_id, recipes)


func _on_recipe_selected(recipe_id: StringName) -> void:
	var result: Dictionary = _crafting_system.begin_craft(
		recipe_id, _player.inventory, _active_craft_station_id
	)
	_hud.set_craft_selection_result(result)


func _on_craft_confirm_requested() -> void:
	var station_id: StringName = _construction_system.get_nearby_station_id()
	var result: Dictionary = _crafting_system.confirm_pending_craft(station_id)
	if bool(result.get("ok", false)):
		var item_id: StringName = StringName(str(result.get("item_id", "")))
		var definition: ItemDefinition = _player.inventory.get_definition(item_id)
		var item_name: String = definition.display_name if definition != null else str(item_id)
		result["message"] = "%d %s crafted." % [int(result.get("quantity", 0)), item_name]
	_hud.set_craft_result(result)


func _on_craft_cancel_requested() -> void:
	if is_instance_valid(_crafting_system):
		_crafting_system.cancel_pending_craft()


func _on_placement_confirm_requested() -> void:
	var result: Dictionary = _construction_system.confirm_placement()
	if not bool(result.get("ok", false)):
		_hud.show_feedback(str(result.get("error", "Placement failed.")))


func _on_dismantle_confirm_requested() -> void:
	var result: Dictionary = _construction_system.confirm_dismantle()
	if not bool(result.get("ok", false)):
		_hud.show_feedback(str(result.get("error", "Dismantling failed.")))


func _record_current_state() -> void:
	_last_recorded_position = _player.global_position
	_last_recorded_camera = _player.camera_manager.get_camera_state()


func _save_now() -> void:
	if not is_instance_valid(_save_manager):
		_hud.show_notice("Save service is unavailable; changes have not been saved.")
		return
	var result: Dictionary = _save_manager.call("save_current")
	if not bool(result.get("ok", false)):
		_hud.show_notice("Save failed: %s" % str(result.get("error", "unknown error")))


func _on_save_completed(slot: int, _saved_at_unix: int) -> void:
	_hud.show_notice("Saved safely to local slot %d." % slot)
	_record_current_state()


func _on_save_failed(_slot: int, message: String) -> void:
	_hud.show_notice("Save failed: %s" % message)


func _on_save_recovered(_slot: int, _source_path: String, _reason: String) -> void:
	_hud.show_notice("Primary save was invalid; loaded the verified backup.")


func _on_inventory_changed(_owner_id: StringName, _revision: int) -> void:
	if is_instance_valid(_save_manager):
		_save_manager.call("mark_dirty")


func _on_active_island_changed(island_id: StringName) -> void:
	var island: IslandScene = _world_manager.get_active_island()
	if island != null:
		_hud.set_world_name(island.definition.display_name, island_id)
	_bind_active_energy_runtime()
	_bind_active_automation_runtime()


func _is_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))
