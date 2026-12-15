class_name FarmingSystem
extends Node

signal farm_state_changed(state: Dictionary)
signal action_completed(message: String)

const MAX_PLOT_DISTANCE: float = 8.0
const PLOT_GRID_SIZE: float = 2.0
const PLOT_COSTS: Array[Dictionary] = [
	{"item_id": &"solarworld.material.plant_fiber", "quantity": 1}
]
const STARTER_PACK_ADDITIONS: Array[Dictionary] = [
	{"item_id": &"solarworld.material.plant_fiber", "quantity": 2},
	{"item_id": &"solarworld.seed.sunbean", "quantity": 4},
	{"item_id": &"solarworld.seed.cloudroot", "quantity": 4},
	{"item_id": &"solarworld.tool.watering_can", "quantity": 1},
	{"item_id": &"solarworld.liquid.rainwater_flask", "quantity": 8},
	{"item_id": &"solarworld.food.forager_meal", "quantity": 2},
]

var catalog: FarmingCatalog = FarmingCatalog.new()
var animal_catalog: AnimalCatalog = AnimalCatalog.new()
var player: PlayerController
var world_manager: WorldManager
var selected_crop_id: StringName = &"solarworld.crop.sunbean"
var selected_soil_id: StringName = &"solarworld.soil.meadow_loam"
var _panel_open: bool = false
var _refresh_elapsed: float = 0.0


func configure(player_controller: PlayerController, active_world_manager: WorldManager) -> bool:
	player = player_controller
	world_manager = active_world_manager
	if (
		player == null
		or world_manager == null
		or not catalog.load_default_definitions()
		or not animal_catalog.load_default_definitions()
	):
		push_error("FarmingSystem requires a player, WorldManager, and valid farm/animal data.")
		return false
	for crop in catalog.get_crops():
		if (
			player.inventory.get_definition(crop.seed_item_id) == null
			or player.inventory.get_definition(crop.harvest_item_id) == null
		):
			push_error("Farming crop inventory items are not registered: %s" % crop.crop_id)
			return false
	if (
		player.inventory.get_definition(IrrigationToolContract.WATERING_TOOL_ID) == null
		or player.inventory.get_definition(IrrigationToolContract.WATER_ITEM_ID) == null
		or player.inventory.get_definition(&"solarworld.material.plant_fiber") == null
	):
		push_error("Farming tools or plot materials are not registered in player inventory.")
		return false
	return true


func get_crops() -> Array[CropDefinition]:
	return catalog.get_crops()


func get_soils() -> Array[SoilDefinition]:
	return catalog.get_soils()


func set_selected_crop(crop_id: StringName) -> bool:
	if catalog.get_crop(crop_id) == null:
		return false
	selected_crop_id = crop_id
	_emit_state()
	return true


func set_selected_soil(soil_id: StringName) -> bool:
	if catalog.get_soil(soil_id) == null:
		return false
	selected_soil_id = soil_id
	_emit_state()
	return true


func set_panel_open(is_open: bool) -> void:
	_panel_open = is_open
	_emit_state()


func prepare_plot_at_aim() -> Dictionary:
	if player == null or player.camera_manager.camera == null:
		return _failure("Player camera is unavailable.")
	var camera: Camera3D = player.camera_manager.camera
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * MAX_PLOT_DISTANCE)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return _failure("Aim at island ground within %.0f m to prepare soil." % MAX_PLOT_DISTANCE)
	var island: IslandScene = _active_island()
	if island == null or not island.get_farm_runtime().is_terrain_collider(hit.get("collider")):
		return _failure("Farm plots can only be prepared on clear island soil.")
	var local_hit: Vector3 = island.to_local(hit["position"])
	var local_position := Vector3(
		snappedf(local_hit.x, PLOT_GRID_SIZE), 0.0, snappedf(local_hit.z, PLOT_GRID_SIZE)
	)
	local_position.y = island.get_surface_height(local_position.x, local_position.z)
	return prepare_plot(local_position, selected_soil_id)


func prepare_plot(local_position: Vector3, soil_type_id: StringName = &"") -> Dictionary:
	var island: IslandScene = _active_island()
	var soil_id: StringName = selected_soil_id if soil_type_id == &"" else soil_type_id
	if island == null or catalog.get_soil(soil_id) == null:
		return _failure("A valid soil type and active island are required.")
	var snapped_position := Vector3(
		snappedf(local_position.x, PLOT_GRID_SIZE), 0.0, snappedf(local_position.z, PLOT_GRID_SIZE)
	)
	snapped_position.y = island.get_surface_height(snapped_position.x, snapped_position.z)
	if (
		player == null
		or (
			player.global_position.distance_to(island.to_global(snapped_position))
			> MAX_PLOT_DISTANCE
		)
	):
		return _failure("Soil preparation exceeds the %.0f m farm distance." % MAX_PLOT_DISTANCE)
	if not island.get_farm_runtime().can_prepare_farm_plot(snapped_position):
		return _failure("The plot needs safe, level ground without another plot or structure.")
	var cost_check: Dictionary = player.inventory.transact(PLOT_COSTS, [], true)
	if not bool(cost_check.get("ok", false)):
		return _failure("One plant fiber is required to mark and prepare a plot.")
	var plot_id: StringName = island.get_farm_runtime().allocate_farm_plot_id()
	var cost_result: Dictionary = player.inventory.transact(PLOT_COSTS, [])
	if not bool(cost_result.get("ok", false)):
		return _failure(str(cost_result.get("error", "Plot preparation cost could not be paid.")))
	var result: Dictionary = island.get_farm_runtime().add_farm_plot(
		plot_id, soil_id, snapped_position
	)
	if not bool(result.get("ok", false)):
		player.inventory.transact([], PLOT_COSTS)
		return _failure(str(result.get("error", "The plot could not be prepared.")))
	var soil: SoilDefinition = catalog.get_soil(soil_id)
	var message: String = "%s prepared. Select a seed and plant it." % soil.display_name
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "plot_id": plot_id, "message": message}


func plant_selected_crop(plot_id: StringName = &"") -> Dictionary:
	var plot: FarmPlot = _resolve_target_plot(plot_id)
	var crop: CropDefinition = catalog.get_crop(selected_crop_id)
	var island: IslandScene = _active_island()
	if plot == null or crop == null or island == null:
		return _failure("Aim at a prepared plot and select a valid crop.")
	var conditions: Dictionary = island.get_farm_runtime().get_crop_conditions(plot.position)
	var placement_check: Dictionary = plot.can_plant(crop, conditions)
	if not bool(placement_check.get("ok", false)):
		return _failure(str(placement_check.get("error", "Crop cannot be planted here.")))
	var seed_cost: Array[Dictionary] = [{"item_id": crop.seed_item_id, "quantity": 1}]
	var seed_check: Dictionary = player.inventory.transact(seed_cost, [], true)
	if not bool(seed_check.get("ok", false)):
		return _failure("You need a %s." % _item_name(crop.seed_item_id))
	var seed_result: Dictionary = player.inventory.transact(seed_cost, [])
	if not bool(seed_result.get("ok", false)):
		return _failure(str(seed_result.get("error", "Seed could not be planted.")))
	var planted: Dictionary = plot.plant_crop(crop, conditions)
	if not bool(planted.get("ok", false)):
		player.inventory.transact([], seed_cost)
		return _failure(str(planted.get("error", "Crop could not be planted.")))
	var message: String = (
		"%s seed planted in %s." % [crop.display_name, plot.get_soil_definition().display_name]
	)
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "crop_id": crop.crop_id, "plot_id": plot.plot_id, "message": message}


func water_target_plot(plot_id: StringName = &"") -> Dictionary:
	var plot: FarmPlot = _resolve_target_plot(plot_id)
	if plot == null:
		return _failure("Aim at a farm plot before watering.")
	if not plot.can_water():
		return _failure("This plot is already sufficiently watered.")
	if not IrrigationToolContract.can_water(player.inventory):
		if player.inventory.get_total_owned_count(IrrigationToolContract.WATERING_TOOL_ID) <= 0:
			return _failure("A watering can is required to water crops.")
		return _failure("No rainwater flasks remain; refill at the Raincatch Cistern.")
	var consumption: Dictionary = IrrigationToolContract.consume_water(player.inventory)
	if not bool(consumption.get("ok", false)):
		return consumption
	var water_result: Dictionary = plot.apply_water()
	if not bool(water_result.get("ok", false)):
		player.inventory.transact(
			[], [{"item_id": IrrigationToolContract.WATER_ITEM_ID, "quantity": 1}]
		)
		return _failure(str(water_result.get("error", "Watering failed.")))
	var message: String = (
		"%s watered. One rainwater flask used." % plot.get_soil_definition().display_name
	)
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "plot_id": plot.plot_id, "moisture": plot.moisture, "message": message}


func remove_crop(plot_id: StringName = &"") -> Dictionary:
	var plot: FarmPlot = _resolve_target_plot(plot_id)
	if plot == null:
		return _failure("Aim at a farm plot before removing its crop.")
	var result: Dictionary = plot.remove_crop()
	if bool(result.get("ok", false)):
		var removed_crop: CropDefinition = catalog.get_crop(
			StringName(str(result.get("crop_id", "")))
		)
		var crop_name: String = removed_crop.display_name if removed_crop != null else "Crop"
		var message: String = "%s removed; no harvest was collected." % crop_name
		action_completed.emit(message)
		_emit_state()
		return {"ok": true, "plot_id": plot.plot_id, "message": message}
	return result


func remove_plot(plot_id: StringName = &"") -> Dictionary:
	var plot: FarmPlot = _resolve_target_plot(plot_id)
	if plot == null:
		return _failure("Aim at a farm plot before removing it.")
	if plot.crop_id != &"":
		return _failure("Harvest or explicitly remove the crop before removing this plot.")
	var island: IslandScene = _active_island()
	var result: Dictionary = island.get_farm_runtime().remove_farm_plot(plot.plot_id)
	if bool(result.get("ok", false)):
		action_completed.emit("Prepared soil removed.")
		_emit_state()
	return result


func collect_water_from_source(source: IrrigationSource, requested_units: int = 4) -> Dictionary:
	if source == null or not is_instance_valid(source) or not _is_near_active_source(source):
		return _failure("Move closer to an irrigation source.")
	return source.draw_water(player.inventory, requested_units)


func claim_starter_pack() -> Dictionary:
	var island: IslandScene = _active_island()
	if island == null:
		return _failure("An active island is required for the farm starter pack.")
	if island.get_farm_runtime().m5_starter_pack_granted:
		return {
			"ok": true, "granted": false, "message": "The farm starter pack was already claimed."
		}
	var result: Dictionary = player.inventory.transact([], STARTER_PACK_ADDITIONS)
	if not bool(result.get("ok", false)):
		return _failure("Make room in your pack before claiming the farm starter kit.")
	island.get_farm_runtime().m5_starter_pack_granted = true
	var message: String = "Farm starter kit received: seeds, a watering can, flasks and plot fiber."
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "granted": true, "message": message}


func deposit_farm_items() -> Dictionary:
	var container: FarmStorageContainer = _nearby_storage_container()
	if container == null:
		return _failure("Move beside the Farm Basket to store farming supplies.")
	var transferred_total: int = 0
	for slot_index in range(player.inventory.get_slot_count()):
		var stack: Dictionary = player.inventory.get_slot(slot_index)
		if stack.is_empty() or not _is_farm_storage_item(StringName(str(stack["item_id"]))):
			continue
		var transfer: Dictionary = player.inventory.transfer_to(container.inventory, slot_index)
		transferred_total += int(transfer.get("transferred", 0))
	if transferred_total <= 0:
		return _failure("No farming supplies could be stored; the basket may be full.")
	var message: String = (
		"Stored %d farming item%s." % [transferred_total, "" if transferred_total == 1 else "s"]
	)
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "transferred": transferred_total, "message": message}


func withdraw_farm_items() -> Dictionary:
	var container: FarmStorageContainer = _nearby_storage_container()
	if container == null:
		return _failure("Move beside the Farm Basket to take stored supplies.")
	var transferred_total: int = 0
	for slot_index in range(container.inventory.get_slot_count()):
		var stack: Dictionary = container.inventory.get_slot(slot_index)
		if stack.is_empty():
			continue
		var transfer: Dictionary = container.inventory.transfer_to(player.inventory, slot_index)
		transferred_total += int(transfer.get("transferred", 0))
	if transferred_total <= 0:
		return _failure("No stored farming supplies could be moved; check pack capacity.")
	var message: String = (
		"Took %d farming item%s from the basket."
		% [transferred_total, "" if transferred_total == 1 else "s"]
	)
	action_completed.emit(message)
	_emit_state()
	return {"ok": true, "transferred": transferred_total, "message": message}


func get_current_state() -> Dictionary:
	var island: IslandScene = _active_island()
	var plot: FarmPlot = _resolve_target_plot()
	var state: Dictionary = {
		"panel_open": _panel_open,
		"selected_crop_id": selected_crop_id,
		"selected_soil_id": selected_soil_id,
		"target_plot_id": &"",
		"can_prepare": false,
		"can_plant": false,
		"can_water": false,
		"can_remove_crop": false,
		"can_remove_plot": false,
		"has_watering_can":
		(
			player != null
			and player.inventory.get_total_owned_count(IrrigationToolContract.WATERING_TOOL_ID) > 0
		),
		"has_plot_material":
		player != null and player.inventory.get_item_count(&"solarworld.material.plant_fiber") > 0,
		"water_count":
		(
			player.inventory.get_item_count(IrrigationToolContract.WATER_ITEM_ID)
			if player != null
			else 0
		),
		"starter_pack_available":
		island != null and not island.get_farm_runtime().m5_starter_pack_granted,
		"can_claim_starter_pack":
		(
			island != null
			and not island.get_farm_runtime().m5_starter_pack_granted
			and player != null
			and bool(player.inventory.transact([], STARTER_PACK_ADDITIONS, true).get("ok", false))
		),
		"animal_count": island.get_farm_runtime().get_animals().size() if island != null else 0,
		"can_invite_animal": _can_invite_animal(island),
		"storage_nearby": _nearby_storage_container() != null,
		"storage_items": _storage_item_count(),
		"status": "Aim at clear ground to prepare soil, or target a plot to tend it.",
	}
	if island != null:
		state["can_prepare"] = _is_ground_targeted()
	if plot == null:
		return state
	var crop: CropDefinition = catalog.get_crop(selected_crop_id)
	var conditions: Dictionary = island.get_farm_runtime().get_crop_conditions(plot.position)
	var plant_check: Dictionary = plot.can_plant(crop, conditions)
	state["target_plot_id"] = plot.plot_id
	state["can_plant"] = (
		bool(plant_check.get("ok", false))
		and player.inventory.get_item_count(crop.seed_item_id) > 0
	)
	state["can_water"] = plot.can_water() and IrrigationToolContract.can_water(player.inventory)
	state["can_remove_crop"] = plot.crop_id != &""
	state["can_remove_plot"] = plot.crop_id == &""
	state["stage"] = plot.get_stage_name()
	state["growth_percent"] = roundi(plot.growth_progress * 100.0)
	state["moisture_percent"] = roundi(plot.moisture * 100.0)
	state["health_percent"] = roundi(plot.health)
	state["crop_name"] = (
		plot.get_crop_definition().display_name if plot.get_crop_definition() != null else "Empty"
	)
	state["soil_name"] = (
		plot.get_soil_definition().display_name
		if plot.get_soil_definition() != null
		else "Unknown soil"
	)
	state["conditions_ok"] = bool(plant_check.get("ok", false))
	state["status"] = _plot_status(plot, plant_check)
	return state


func _process(delta: float) -> void:
	_refresh_elapsed += delta
	if _refresh_elapsed < 0.5:
		return
	_refresh_elapsed = 0.0
	if _panel_open:
		_emit_state()


func _resolve_target_plot(plot_id: StringName = &"") -> FarmPlot:
	var island: IslandScene = _active_island()
	if island == null:
		return null
	if plot_id != &"":
		var explicit_plot: FarmPlot = island.get_farm_runtime().get_farm_plot(plot_id)
		return explicit_plot if _is_near_plot(explicit_plot) else null
	if player == null:
		return null
	var detector: InteractionDetector = player.camera_manager.get_interaction_detector()
	if detector == null:
		return null
	var target: Interactable = detector.current_target
	if target is FarmPlot:
		return target as FarmPlot
	return null


func _is_near_plot(plot: FarmPlot) -> bool:
	return (
		is_instance_valid(plot)
		and player != null
		and player.global_position.distance_to(plot.global_position) <= 4.0
	)


func _is_ground_targeted() -> bool:
	if player == null or player.camera_manager.camera == null:
		return false
	var camera: Camera3D = player.camera_manager.camera
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * MAX_PLOT_DISTANCE)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.exclude = [player.get_rid()]
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	var island: IslandScene = _active_island()
	if (
		hit.is_empty()
		or island == null
		or not island.get_farm_runtime().is_terrain_collider(hit.get("collider"))
	):
		return false
	var local_hit: Vector3 = island.to_local(hit["position"])
	var local_position := Vector3(
		snappedf(local_hit.x, PLOT_GRID_SIZE), 0.0, snappedf(local_hit.z, PLOT_GRID_SIZE)
	)
	local_position.y = island.get_surface_height(local_position.x, local_position.z)
	return island.get_farm_runtime().can_prepare_farm_plot(local_position)


func _active_island() -> IslandScene:
	return world_manager.get_active_island() if world_manager != null else null


func _can_invite_animal(island: IslandScene) -> bool:
	if island == null or player == null:
		return false
	var definition: AnimalDefinition = animal_catalog.get_definition(
		&"solarworld.animal.mossback_forager"
	)
	if definition == null or island.get_farm_runtime().get_animals().size() >= 16:
		return false
	var species_count: int = 0
	for animal in island.get_farm_runtime().get_animals():
		if animal.definition.species_id == definition.species_id:
			species_count += 1
	return (
		species_count < definition.maximum_instances_per_island
		and player.inventory.get_item_count(&"solarworld.material.plant_fiber") >= 2
		and player.inventory.get_item_count(&"solarworld.food.forager_meal") >= 1
	)


func _nearby_storage_container() -> FarmStorageContainer:
	var island: IslandScene = _active_island()
	if island == null or player == null:
		return null
	var container: FarmStorageContainer = island.get_farm_runtime().get_farm_storage()
	return container if container != null and container.is_actor_near(player) else null


func _is_near_active_source(source: IrrigationSource) -> bool:
	var island: IslandScene = _active_island()
	return (
		island != null
		and source.get_parent() == island.get_farm_runtime()._get_farm_utilities_root()
		and player.global_position.distance_to(source.global_position) <= 4.5
	)


func _is_farm_storage_item(item_id: StringName) -> bool:
	var definition: ItemDefinition = player.inventory.get_definition(item_id)
	return (
		definition != null
		and (
			definition.category in [&"seed", &"food", &"animal_product", &"liquid", &"tool"]
			or item_id == &"solarworld.material.plant_fiber"
		)
	)


func _storage_item_count() -> int:
	var island: IslandScene = _active_island()
	if island == null or island.get_farm_runtime().get_farm_storage() == null:
		return 0
	var total: int = 0
	for stack in island.get_farm_runtime().get_farm_storage().inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack["quantity"])
	return total


func _plot_status(plot: FarmPlot, plant_check: Dictionary) -> String:
	var crop: CropDefinition = plot.get_crop_definition()
	if crop == null:
		return "%s · prepared and ready for a seed." % plot.get_soil_definition().display_name
	var status: String = (
		"%s · %s · %d%% grown · %d%% moisture · %d%% health"
		% [
			crop.display_name,
			plot.get_stage_name().capitalize(),
			roundi(plot.growth_progress * 100.0),
			roundi(plot.moisture * 100.0),
			roundi(plot.health),
		]
	)
	if plot.is_harvestable():
		return status + " · ready to harvest with USE"
	if plot.health < 45.0:
		status += " · crop is stressed; restore compatible light and moisture to recover"
	if plot.can_water() and not IrrigationToolContract.can_water(player.inventory):
		status += " · watering needs a can and rainwater flask; collect flasks at the cistern"
	if not bool(plant_check.get("ok", false)) and plot.growth_progress <= 0.0:
		status += " · " + str(plant_check.get("error", "environment unsuitable"))
	return status


func _item_name(item_id: StringName) -> String:
	var definition: ItemDefinition = (
		player.inventory.get_definition(item_id) if player != null else null
	)
	return definition.display_name if definition != null else str(item_id)


func _emit_state() -> void:
	farm_state_changed.emit(get_current_state())


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
