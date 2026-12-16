class_name ConstructionSystem
extends Node

signal build_mode_changed(is_active: bool)
signal construction_state_changed(state: Dictionary)
signal action_completed(message: String)

const MAX_PLACEMENT_DISTANCE: float = 10.0
const MAX_DISMANTLE_DISTANCE: float = 5.0
const NEARBY_WORKSTATION_DISTANCE: float = 3.6
const WORLD_COLLISION_MASK: int = 5

var catalog: BuildingCatalog = BuildingCatalog.new()
var player: PlayerController
var world_manager: WorldManager
var is_build_mode_active: bool = false
var is_dismantle_mode: bool = false
var placement_mode: StringName = &"free"
var selected_building_id: StringName = &""
var rotation_steps: int = 0

var _preview: PlacedStructure
var _preview_island: IslandScene
var _candidate_state: Dictionary = {"ok": false, "error": "Choose a building piece."}
var _last_aim_world_position: Vector3 = Vector3.ZERO
var _has_aim_position: bool = false
var _target_structure_id: StringName = &""
var _refresh_elapsed: float = 0.0


func configure(player_controller: PlayerController, active_world_manager: WorldManager) -> bool:
	player = player_controller
	world_manager = active_world_manager
	if player == null or world_manager == null or not catalog.load_default_definitions():
		push_error("ConstructionSystem requires a player, WorldManager, and valid building data.")
		return false
	return true


func get_buildings() -> Array[BuildingDefinition]:
	return catalog.get_definitions()


func get_building(building_id: StringName) -> BuildingDefinition:
	return catalog.get_definition(building_id)


func toggle_build_mode() -> void:
	if is_build_mode_active:
		cancel_build_mode()
	else:
		open_build_mode()


func open_build_mode() -> bool:
	if player == null or world_manager == null or world_manager.get_active_island() == null:
		return false
	is_build_mode_active = true
	is_dismantle_mode = false
	_target_structure_id = &""
	_candidate_state = {"ok": false, "error": "Choose a building piece."}
	build_mode_changed.emit(true)
	_emit_state()
	return true


func cancel_build_mode() -> void:
	if not is_build_mode_active:
		return
	is_build_mode_active = false
	is_dismantle_mode = false
	_target_structure_id = &""
	_candidate_state = {"ok": false, "error": "Build mode closed."}
	_has_aim_position = false
	_clear_preview()
	build_mode_changed.emit(false)
	_emit_state()


func select_building(building_id: StringName) -> bool:
	if not is_build_mode_active or catalog.get_definition(building_id) == null:
		return false
	selected_building_id = building_id
	rotation_steps = 0
	is_dismantle_mode = false
	_target_structure_id = &""
	_ensure_preview()
	if _has_aim_position:
		preview_at_world_position(_last_aim_world_position)
	else:
		_candidate_state = {"ok": false, "error": "Aim at safe island ground to preview."}
		_emit_state()
	return true


func set_placement_mode(mode: StringName) -> bool:
	if mode not in [&"free", &"grid"]:
		return false
	placement_mode = mode
	if _has_aim_position and is_build_mode_active and not is_dismantle_mode:
		preview_at_world_position(_last_aim_world_position)
	else:
		_emit_state()
	return true


func rotate_selected() -> void:
	if not is_build_mode_active or is_dismantle_mode or selected_building_id == &"":
		return
	rotation_steps = posmod(rotation_steps + 1, 4)
	if _has_aim_position:
		preview_at_world_position(_last_aim_world_position)
	else:
		_emit_state()


func set_dismantle_mode(enabled: bool) -> void:
	if not is_build_mode_active and enabled and not open_build_mode():
		return
	is_dismantle_mode = enabled
	_target_structure_id = &""
	if enabled:
		_clear_preview()
	else:
		_ensure_preview()
	if _has_aim_position and not enabled:
		preview_at_world_position(_last_aim_world_position)
	else:
		_emit_state()


func evaluate_placement(world_position: Vector3) -> Dictionary:
	if not is_build_mode_active or is_dismantle_mode:
		return {"ok": false, "error": "Build placement is not active."}
	var island: IslandScene = world_manager.get_active_island() if world_manager != null else null
	var building: BuildingDefinition = catalog.get_definition(selected_building_id)
	if island == null or building == null:
		return {"ok": false, "error": "Select a valid piece on the active island."}
	var island_position: Vector3 = island.to_local(world_position)
	if not island.contains_world_position(world_position, 1.08):
		return {"ok": false, "error": "Aim at the active island's safe ground."}
	var local_x: float = island_position.x
	var local_z: float = island_position.z
	if placement_mode == &"grid":
		local_x = snappedf(local_x, building.snap_size)
		local_z = snappedf(local_z, building.snap_size)
	var local_position := Vector3(local_x, island.get_surface_height(local_x, local_z), local_z)
	var target_world_position: Vector3 = island.to_global(local_position)
	if (
		player == null
		or player.global_position.distance_to(target_world_position) > MAX_PLACEMENT_DISTANCE
	):
		return {
			"ok": false,
			"error": "Placement exceeds the %.0f m build distance." % MAX_PLACEMENT_DISTANCE,
			"local_position": local_position,
			"world_position": target_world_position,
		}
	var placement_check: Dictionary = island.can_place_structure(
		building, local_position, rotation_steps
	)
	if not bool(placement_check.get("ok", false)):
		return {
			"ok": false,
			"error": str(placement_check.get("error", "Placement is blocked.")),
			"local_position": local_position,
			"world_position": target_world_position,
		}
	var inventory_check: Dictionary = player.inventory.transact(building.costs, [], true)
	if not bool(inventory_check.get("ok", false)):
		return {
			"ok": false,
			"error": str(inventory_check.get("error", "Required materials are missing.")),
			"local_position": local_position,
			"world_position": target_world_position,
		}
	return {
		"ok": true,
		"building_id": building.building_id,
		"local_position": local_position,
		"world_position": target_world_position,
		"rotation_steps": rotation_steps,
		"placement_mode": placement_mode,
	}


func preview_at_world_position(world_position: Vector3) -> Dictionary:
	_last_aim_world_position = world_position
	_has_aim_position = true
	_candidate_state = evaluate_placement(world_position)
	_update_preview_visual()
	_emit_state()
	return _candidate_state.duplicate(true)


func confirm_placement() -> Dictionary:
	if not is_build_mode_active or is_dismantle_mode:
		return _failure("Build placement is not active.")
	if not _has_aim_position:
		return _failure("Aim at island ground before placing a structure.")
	var candidate: Dictionary = evaluate_placement(_last_aim_world_position)
	if not bool(candidate.get("ok", false)):
		_candidate_state = candidate
		_update_preview_visual()
		_emit_state()
		return _failure(str(candidate.get("error", "Placement is invalid.")))
	var island: IslandScene = world_manager.get_active_island()
	var building: BuildingDefinition = catalog.get_definition(selected_building_id)
	var removal_result: Dictionary = player.inventory.transact(building.costs, [])
	if not bool(removal_result.get("ok", false)):
		return _failure(
			str(removal_result.get("error", "Required materials could not be consumed."))
		)
	var structure_id: StringName = island.allocate_structure_id()
	var placement_result: Dictionary = island.place_structure(
		building.building_id,
		structure_id,
		candidate["local_position"],
		rotation_steps,
		placement_mode
	)
	if not bool(placement_result.get("ok", false)):
		player.inventory.transact([], building.costs)
		_candidate_state = evaluate_placement(_last_aim_world_position)
		_update_preview_visual()
		_emit_state()
		return _failure(str(placement_result.get("error", "The structure could not be placed.")))
	_candidate_state = evaluate_placement(_last_aim_world_position)
	_update_preview_visual()
	_emit_state()
	var message: String = "%s placed." % building.display_name
	action_completed.emit(message)
	return {"ok": true, "structure_id": structure_id, "message": message}


func select_dismantle_target(structure_id: StringName) -> bool:
	if not is_build_mode_active or not is_dismantle_mode or world_manager == null or player == null:
		return false
	var island: IslandScene = world_manager.get_active_island()
	var structure: PlacedStructure = (
		island.get_placed_structure(structure_id) if island != null else null
	)
	if (
		structure == null
		or not is_instance_valid(structure)
		or player.global_position.distance_to(structure.global_position) > MAX_DISMANTLE_DISTANCE
	):
		return false
	_target_structure_id = structure_id
	_candidate_state = {"ok": true, "error": "Target: %s" % structure.definition.display_name}
	_emit_state()
	return true


func confirm_dismantle() -> Dictionary:
	if not is_build_mode_active or not is_dismantle_mode or _target_structure_id == &"":
		return _failure("Aim at a placed structure in dismantle mode.")
	var island: IslandScene = world_manager.get_active_island()
	var structure: PlacedStructure = island.get_placed_structure(_target_structure_id)
	if structure == null or not is_instance_valid(structure):
		return _failure("The targeted structure is no longer available.")
	if player.global_position.distance_to(structure.global_position) > MAX_DISMANTLE_DISTANCE:
		return _failure("Move closer to dismantle this structure.")
	var building: BuildingDefinition = structure.definition
	var automation_runtime: IslandAutomationRuntime = island.get_automation_runtime()
	if is_instance_valid(automation_runtime):
		var automation_check: Dictionary = automation_runtime.can_remove_structure(
			_target_structure_id
		)
		if not bool(automation_check.get("ok", false)):
			return _failure(
				str(automation_check.get("error", "Automation state prevents dismantling."))
			)
	var capacity_check: Dictionary = player.inventory.transact([], building.costs, true)
	if not bool(capacity_check.get("ok", false)):
		return _failure(
			"Cannot dismantle: %s" % str(capacity_check.get("error", "inventory is full."))
		)
	var refund_result: Dictionary = player.inventory.transact([], building.costs)
	if not bool(refund_result.get("ok", false)):
		return _failure(str(refund_result.get("error", "Materials could not be refunded.")))
	var removal_result: Dictionary = island.remove_placed_structure(_target_structure_id)
	if not bool(removal_result.get("ok", false)):
		player.inventory.transact(building.costs, [])
		return _failure(str(removal_result.get("error", "Structure could not be removed.")))
	var removed_id: StringName = _target_structure_id
	_target_structure_id = &""
	var message: String = "%s dismantled; materials refunded." % building.display_name
	_candidate_state = {"ok": false, "error": "Aim at another structure to dismantle."}
	_emit_state()
	action_completed.emit(message)
	return {"ok": true, "structure_id": removed_id, "refunded": building.costs, "message": message}


func get_nearby_station_id() -> StringName:
	var structure: PlacedStructure = get_nearby_workstation()
	return structure.definition.workstation_id if is_instance_valid(structure) else &"hand"


func get_nearby_workstation() -> PlacedStructure:
	if player == null or world_manager == null:
		return null
	var island: IslandScene = world_manager.get_active_island()
	if island == null:
		return null
	var nearest_distance: float = NEARBY_WORKSTATION_DISTANCE
	var nearest_station: PlacedStructure
	for structure in island.get_placed_structures():
		if structure.definition == null or str(structure.definition.workstation_id).is_empty():
			continue
		var distance: float = player.global_position.distance_to(structure.global_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_station = structure
	return nearest_station


func is_nearby_station_powered(station_id: StringName) -> bool:
	var structure: PlacedStructure = get_nearby_workstation()
	if not is_instance_valid(structure) or structure.definition.workstation_id != station_id:
		return false
	if structure.definition.energy_role != EnergyContract.ROLE_CONSUMER:
		return true
	return structure.is_energy_powered()


func get_target_structure_id() -> StringName:
	return _target_structure_id


func get_current_state() -> Dictionary:
	var state: Dictionary = {
		"active": is_build_mode_active,
		"dismantle_mode": is_dismantle_mode,
		"placement_mode": placement_mode,
		"building_id": selected_building_id,
		"rotation_steps": rotation_steps,
		"target_structure_id": _target_structure_id,
	}
	for key in _candidate_state:
		state[key] = _candidate_state[key]
	return state


func _process(delta: float) -> void:
	if not is_build_mode_active:
		return
	_refresh_elapsed += delta
	if _refresh_elapsed < 0.08:
		return
	_refresh_elapsed = 0.0
	if is_dismantle_mode:
		_update_dismantle_target()
	else:
		_update_placement_from_camera()


func _update_placement_from_camera() -> void:
	if player == null or player.camera_manager.camera == null:
		_candidate_state = {"ok": false, "error": "Player camera is unavailable."}
		_clear_preview()
		_emit_state()
		return
	var camera: Camera3D = player.camera_manager.camera
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * (MAX_PLACEMENT_DISTANCE + 4.0)
	)
	query.collision_mask = WORLD_COLLISION_MASK
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	var result: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		_has_aim_position = false
		_candidate_state = {"ok": false, "error": "Aim at safe island ground within build range."}
		if is_instance_valid(_preview):
			_preview.visible = false
		_emit_state()
		return
	preview_at_world_position(result["position"])


func _update_dismantle_target() -> void:
	_target_structure_id = &""
	var hit: Dictionary = _raycast_from_camera(MAX_PLACEMENT_DISTANCE + 4.0)
	if not hit.is_empty():
		var structure: PlacedStructure = _find_structure_in_ancestors(hit.get("collider"))
		if (
			structure != null
			and is_instance_valid(structure)
			and (
				player.global_position.distance_to(structure.global_position)
				<= MAX_DISMANTLE_DISTANCE
			)
		):
			_target_structure_id = structure.structure_id
	_candidate_state = (
		{"ok": true, "error": "Target: %s" % _target_structure_id}
		if _target_structure_id != &""
		else {
			"ok": false,
			"error": "Aim at a placed structure within %.0f m." % MAX_DISMANTLE_DISTANCE
		}
	)
	_emit_state()


func _raycast_from_camera(max_distance: float) -> Dictionary:
	if player == null or player.camera_manager.camera == null:
		return {}
	var camera: Camera3D = player.camera_manager.camera
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * max_distance)
	query.collision_mask = WORLD_COLLISION_MASK
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	return camera.get_world_3d().direct_space_state.intersect_ray(query)


func _find_structure_in_ancestors(collider: Variant) -> PlacedStructure:
	if not collider is Node:
		return null
	var candidate: Node = collider as Node
	while candidate != null:
		if candidate is PlacedStructure:
			return candidate as PlacedStructure
		candidate = candidate.get_parent()
	return null


func _ensure_preview() -> void:
	var building: BuildingDefinition = catalog.get_definition(selected_building_id)
	var island: IslandScene = world_manager.get_active_island() if world_manager != null else null
	if building == null or island == null or is_dismantle_mode:
		_clear_preview()
		return
	if (
		is_instance_valid(_preview)
		and (_preview.definition != building or _preview_island != island)
	):
		_clear_preview()
	if is_instance_valid(_preview):
		return
	_preview = PlacedStructure.new()
	_preview.name = "ConstructionPreview"
	_preview.configure(
		building, &"solarworld.preview.structure", rotation_steps, placement_mode, true
	)
	_preview_island = island
	island.add_child(_preview)


func _update_preview_visual() -> void:
	if not is_build_mode_active or is_dismantle_mode:
		_clear_preview()
		return
	_ensure_preview()
	if not is_instance_valid(_preview):
		return
	if _candidate_state.has("local_position"):
		_preview.position = _candidate_state["local_position"]
		_preview.rotation.y = float(rotation_steps) * PI * 0.5
		_preview.visible = true
		_preview.set_preview_valid(bool(_candidate_state.get("ok", false)))
	else:
		_preview.visible = false


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null
	_preview_island = null


func _emit_state() -> void:
	construction_state_changed.emit(get_current_state())


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
