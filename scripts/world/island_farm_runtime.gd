class_name IslandFarmRuntime
extends Node

const MOSSBACK_FORAGER_DEFINITION: AnimalDefinition = preload(
	"res://data/animals/mossback_forager.tres"
)

var island: IslandScene
var definition: IslandDefinition
var m5_starter_pack_granted: bool:
	get:
		return _m5_starter_pack_granted
	set(value):
		if _m5_starter_pack_granted == value:
			return
		_m5_starter_pack_granted = value
		_mark_runtime_state_changed()
var _farming_catalog: FarmingCatalog = FarmingCatalog.new()
var _animal_catalog: AnimalCatalog = AnimalCatalog.new()
var _building_catalog: BuildingCatalog
var _placement_validator: BuildingPlacementValidator
var _terrain_collision_body: StaticBody3D
var _resource_nodes: Dictionary = {}
var _farm_plots: Dictionary = {}
var _animals: Dictionary = {}
var _next_farm_plot_ordinal: int = 1
var _next_animal_ordinal: int = 1
var _raincatch_cistern: RaincatchCistern
var _farm_storage: FarmStorageContainer
var _farm_plots_root: Node3D
var _animals_root: Node3D
var _farm_utilities_root: Node3D
var _farm_storage_root: Node3D
var _m5_starter_pack_granted: bool = false
var _m5_simulation_elapsed: float = 0.0
var _m5_dirty_elapsed: float = 0.0
var _m5_simulation_dirty: bool = false
var _animal_simulation_debt: Dictionary = {}


func configure(
	owner: IslandScene,
	terrain_body: StaticBody3D,
	plot_root: Node3D,
	animal_root: Node3D,
	utilities_root: Node3D,
	storage_root: Node3D,
	building_catalog: BuildingCatalog,
	placement_validator: BuildingPlacementValidator
) -> bool:
	if (
		owner == null
		or owner.definition == null
		or terrain_body == null
		or plot_root == null
		or animal_root == null
		or utilities_root == null
		or storage_root == null
		or building_catalog == null
		or placement_validator == null
	):
		return false
	island = owner
	definition = owner.definition
	_terrain_collision_body = terrain_body
	_farm_plots_root = plot_root
	_animals_root = animal_root
	_farm_utilities_root = utilities_root
	_farm_storage_root = storage_root
	_building_catalog = building_catalog
	_placement_validator = placement_validator
	_resource_nodes.clear()
	for resource_node in island.get_resource_nodes():
		_resource_nodes[resource_node.stable_id] = resource_node
	if (
		not _farming_catalog.load_default_definitions()
		or not _animal_catalog.load_default_definitions()
	):
		return false
	_build_farming_and_animals()
	return true


func simulate(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not is_instance_valid(island):
		return
	_m5_simulation_elapsed += delta
	_m5_dirty_elapsed += delta
	if _m5_simulation_elapsed < 1.0:
		return
	var simulation_step: float = minf(_m5_simulation_elapsed, 5.0)
	_m5_simulation_elapsed = 0.0
	var changed: bool = false
	for plot in get_farm_plots():
		changed = plot.advance_time(simulation_step, get_crop_conditions(plot.position)) or changed
	if is_instance_valid(_raincatch_cistern):
		changed = _raincatch_cistern.advance_time(simulation_step) or changed
	var player: Node3D = island.get_tree().get_first_node_in_group("player_character") as Node3D
	var player_position: Vector3 = player.global_position if player != null else Vector3.ZERO
	for animal in get_animals():
		var distance_to_player: float = animal.global_position.distance_to(player_position)
		if distance_to_player <= animal.definition.active_simulation_range:
			_animal_simulation_debt[animal.animal_id] = 0.0
			changed = animal.simulate(simulation_step, player_position) or changed
		else:
			var accumulated: float = (
				float(_animal_simulation_debt.get(animal.animal_id, 0.0)) + simulation_step
			)
			if accumulated >= 10.0:
				_animal_simulation_debt[animal.animal_id] = 0.0
				changed = animal.simulate(accumulated, player_position) or changed
			else:
				_animal_simulation_debt[animal.animal_id] = accumulated
	if changed:
		_m5_simulation_dirty = true
	if _m5_simulation_dirty and _m5_dirty_elapsed >= 8.0:
		_m5_simulation_dirty = false
		_m5_dirty_elapsed = 0.0
		_mark_runtime_state_changed()


func reset_runtime_state(spawn_authored_animals: bool = true) -> void:
	_reset_m5_runtime_state(spawn_authored_animals)


func serialize_state() -> Dictionary:
	var farm_plot_states: Array[Dictionary] = []
	for plot in get_farm_plots():
		farm_plot_states.append(plot.serialize_state())
	var animal_states: Array[Dictionary] = []
	for animal in get_animals():
		animal_states.append(animal.serialize_state())
	return {
		"farm_plots": farm_plot_states,
		"next_farm_plot_ordinal": _next_farm_plot_ordinal,
		"animals": animal_states,
		"next_animal_ordinal": _next_animal_ordinal,
		"m5_starter_pack_granted": _m5_starter_pack_granted,
		"raincatch":
		_raincatch_cistern.serialize_state() if is_instance_valid(_raincatch_cistern) else {},
		"farm_storage": _farm_storage.serialize_state() if is_instance_valid(_farm_storage) else {},
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var structure_states: Variant = state.get("structures", [])
	if not structure_states is Array or not _is_runtime_header_valid(state):
		return false
	var plot_result: Dictionary = _validated_farm_plot_positions(state, structure_states)
	if not bool(plot_result.get("ok", false)):
		return false
	if (
		(state.has("raincatch") or state.has("farm_storage"))
		and _structure_states_overlap_farm_utilities(structure_states)
	):
		return false
	return _validate_animal_states(state, plot_result["positions"], structure_states)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	_reset_m5_runtime_state(not state.has("animals"))
	for plot_state in state.get("farm_plots", []):
		var plot_id: StringName = StringName(plot_state["plot_id"])
		var soil_id: StringName = StringName(plot_state["soil_id"])
		var position_data: Array = plot_state["position"]
		var local_position := Vector3(
			float(position_data[0]), float(position_data[1]), float(position_data[2])
		)
		var plot := FarmPlot.new()
		if not plot.configure(plot_id, soil_id, island, _farming_catalog, local_position):
			return false
		_farm_plots_root.add_child(plot)
		_farm_plots[plot_id] = plot
		if not plot.restore_state(plot_state):
			return false
	_next_farm_plot_ordinal = int(state.get("next_farm_plot_ordinal", _next_farm_plot_ordinal))

	if state.has("animals"):
		for animal_state in state["animals"]:
			var animal_id: StringName = StringName(animal_state["animal_id"])
			var species_id: StringName = StringName(animal_state["species_id"])
			var animal_definition: AnimalDefinition = _animal_catalog.get_definition(species_id)
			var position_data: Array = animal_state["position"]
			var local_position := Vector3(
				float(position_data[0]), float(position_data[1]), float(position_data[2])
			)
			var spawned: Dictionary = spawn_animal(species_id, local_position, animal_id)
			if not bool(spawned.get("ok", false)):
				return false
			var animal: FarmAnimal = spawned["animal"] as FarmAnimal
			if animal_definition == null or not animal.restore_state(animal_state):
				return false
		_next_animal_ordinal = int(state.get("next_animal_ordinal", _next_animal_ordinal))

	_m5_starter_pack_granted = bool(state.get("m5_starter_pack_granted", false))
	if state.has("raincatch") and not _raincatch_cistern.restore_state(state["raincatch"]):
		return false
	if state.has("farm_storage") and not _farm_storage.restore_state(state["farm_storage"]):
		return false
	return true


func _build_farming_and_animals() -> void:
	var cistern := RaincatchCistern.new()
	cistern.name = "RaincatchCistern"
	if cistern.configure(island, StringName("%s.irrigation.raincatch" % str(definition.island_id))):
		cistern.position = Vector3(-6.0, _surface_height(-6.0, 1.5), 1.5)
		_farm_utilities_root.add_child(cistern)
		_raincatch_cistern = cistern
	var storage := FarmStorageContainer.new()
	storage.name = "FarmBasket"
	if storage.configure(island, StringName("%s.storage.farm_basket" % str(definition.island_id))):
		storage.position = Vector3(4.0, _surface_height(4.0, 2.5), 2.5)
		_farm_storage_root.add_child(storage)
		_farm_storage = storage
	_spawn_authored_animals()


func _spawn_authored_animals() -> void:
	var fallback_sites: Array[Vector2] = [
		Vector2(3.0, 5.0),
		Vector2(-2.0, 5.0),
		Vector2(7.0, 2.0),
		Vector2(-3.0, -5.0),
		Vector2(8.0, -2.0),
		Vector2(-8.0, 3.0),
	]
	for authored_site in definition.animal_sites:
		var candidates: Array[Vector2] = [authored_site]
		for fallback_site in fallback_sites:
			if not candidates.has(fallback_site):
				candidates.append(fallback_site)
		var spawned: bool = false
		for animal_site in candidates:
			var local_position := Vector3(
				animal_site.x, _surface_height(animal_site.x, animal_site.y), animal_site.y
			)
			var result: Dictionary = spawn_animal(
				MOSSBACK_FORAGER_DEFINITION.species_id, local_position
			)
			if bool(result.get("ok", false)):
				spawned = true
				break
		if not spawned:
			push_warning("An authored animal could not be placed on safe island ground.")


func get_crop_conditions(local_position: Vector3) -> Dictionary:
	var sunlight: float = definition.ambient_sunlight
	for tree_site in definition.tree_sites:
		if tree_site.distance_to(Vector2(local_position.x, local_position.z)) <= 3.8:
			sunlight = minf(sunlight, 0.54)
	for structure in _get_placed_structures():
		if structure.definition == null or structure.definition.visual_kind != &"canopy":
			continue
		var horizontal_position := Vector2(structure.position.x, structure.position.z)
		var shade_radius: float = (
			maxf(structure.definition.footprint.x, structure.definition.footprint.y) * 0.55
		)
		if (
			horizontal_position.distance_to(Vector2(local_position.x, local_position.z))
			<= shade_radius
		):
			sunlight = minf(sunlight, 0.38)
	return {
		"environment_id": str(definition.environment_id),
		"sunlight": clampf(sunlight, 0.0, 1.0),
		"temperature_c": definition.ambient_temperature_c,
	}


func is_terrain_collider(collider: Variant) -> bool:
	return is_instance_valid(_terrain_collision_body) and collider == _terrain_collision_body


func is_farm_plot_surface_valid(local_position: Vector3) -> bool:
	if not is_instance_valid(island) or island.definition == null:
		return false
	if (
		not _is_number(local_position.x)
		or not _is_number(local_position.y)
		or not _is_number(local_position.z)
	):
		return false
	if absf(local_position.y - _surface_height(local_position.x, local_position.z)) > 0.12:
		return false
	var extents: Vector2 = definition.half_extents
	var center := Vector2(local_position.x, local_position.z)
	if Vector2(center.x / extents.x, center.y / extents.y).length() > 0.87:
		return false
	var minimum_height: float = INF
	var maximum_height: float = -INF
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var corner: Vector2 = center + Vector2(0.86 * x_sign, 0.86 * z_sign)
			if Vector2(corner.x / extents.x, corner.y / extents.y).length() > 0.90:
				return false
			var height: float = _surface_height(corner.x, corner.y)
			minimum_height = minf(minimum_height, height)
			maximum_height = maxf(maximum_height, height)
	return maximum_height - minimum_height <= 0.42


func can_prepare_farm_plot(local_position: Vector3) -> bool:
	if not is_farm_plot_surface_valid(local_position):
		return false
	var center := Vector2(local_position.x, local_position.z)
	for plot in get_farm_plots():
		if center.distance_to(Vector2(plot.position.x, plot.position.z)) < 1.85:
			return false
	for animal in get_animals():
		if center.distance_to(Vector2(animal.position.x, animal.position.z)) < 1.8:
			return false
	if (
		is_instance_valid(_raincatch_cistern)
		and (
			center.distance_to(
				Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z)
			)
			< 2.0
		)
	):
		return false
	if (
		is_instance_valid(_farm_storage)
		and center.distance_to(Vector2(_farm_storage.position.x, _farm_storage.position.z)) < 1.8
	):
		return false
	for structure in _get_placed_structures():
		if structure.definition == null:
			continue
		var footprint: Vector2 = structure.definition.footprint
		if structure.rotation_steps % 2 == 1:
			footprint = Vector2(footprint.y, footprint.x)
		var delta: Vector2 = center - Vector2(structure.position.x, structure.position.z)
		if absf(delta.x) < footprint.x * 0.5 + 0.95 and absf(delta.y) < footprint.y * 0.5 + 0.95:
			return false
	return true


func can_place_building(
	building: BuildingDefinition, local_position: Vector3, rotation_steps: int
) -> bool:
	if (
		building == null
		or not building.is_valid()
		or rotation_steps < 0
		or rotation_steps > 3
		or not _is_number(local_position.x)
		or not _is_number(local_position.y)
		or not _is_number(local_position.z)
	):
		return false
	var half_footprint: Vector2 = building.footprint * 0.5
	if rotation_steps % 2 == 1:
		half_footprint = Vector2(half_footprint.y, half_footprint.x)
	var center := Vector2(local_position.x, local_position.z)
	for plot in get_farm_plots():
		if _horizontal_footprints_overlap(
			center,
			half_footprint + Vector2(0.05, 0.05),
			Vector2(plot.position.x, plot.position.z),
			Vector2(0.9, 0.9)
		):
			return false
	for animal in get_animals():
		if _horizontal_footprints_overlap(
			center,
			half_footprint,
			Vector2(animal.position.x, animal.position.z),
			Vector2(0.55, 0.55)
		):
			return false
	if (
		is_instance_valid(_raincatch_cistern)
		and _horizontal_footprints_overlap(
			center,
			half_footprint,
			Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z),
			Vector2(0.9, 0.65)
		)
	):
		return false
	if (
		is_instance_valid(_farm_storage)
		and _horizontal_footprints_overlap(
			center,
			half_footprint,
			Vector2(_farm_storage.position.x, _farm_storage.position.z),
			Vector2(0.6, 0.45)
		)
	):
		return false
	return true


func _horizontal_footprints_overlap(
	first_center: Vector2,
	first_half_size: Vector2,
	second_center: Vector2,
	second_half_size: Vector2
) -> bool:
	var separation: Vector2 = first_center - second_center
	return (
		absf(separation.x) < first_half_size.x + second_half_size.x
		and absf(separation.y) < first_half_size.y + second_half_size.y
	)


func is_animal_position_valid(local_position: Vector2, ignore_animal_id: StringName = &"") -> bool:
	if not is_finite(local_position.x) or not is_finite(local_position.y):
		return false
	var extents: Vector2 = definition.half_extents
	if Vector2(local_position.x / extents.x, local_position.y / extents.y).length() > 0.87:
		return false
	for animal in get_animals():
		if animal.animal_id == ignore_animal_id:
			continue
		if Vector2(animal.position.x, animal.position.z).distance_to(local_position) < 1.2:
			return false
	for plot in get_farm_plots():
		if Vector2(plot.position.x, plot.position.z).distance_to(local_position) < 1.15:
			return false
	if (
		is_instance_valid(_raincatch_cistern)
		and (
			Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z).distance_to(
				local_position
			)
			< 1.5
		)
	):
		return false
	if (
		is_instance_valid(_farm_storage)
		and (
			Vector2(_farm_storage.position.x, _farm_storage.position.z).distance_to(local_position)
			< 1.3
		)
	):
		return false
	for structure in _get_placed_structures():
		if structure.definition == null:
			continue
		var footprint: Vector2 = structure.definition.footprint
		if structure.rotation_steps % 2 == 1:
			footprint = Vector2(footprint.y, footprint.x)
		var delta: Vector2 = local_position - Vector2(structure.position.x, structure.position.z)
		if absf(delta.x) < footprint.x * 0.5 + 0.55 and absf(delta.y) < footprint.y * 0.5 + 0.55:
			return false
	return true


func allocate_farm_plot_id() -> StringName:
	while _next_farm_plot_ordinal < 9000000000000000:
		var candidate: StringName = StringName(
			"%s.farmplot.%06d" % [str(definition.island_id), _next_farm_plot_ordinal]
		)
		_next_farm_plot_ordinal += 1
		if not _farm_plots.has(candidate):
			return candidate
	return &""


func add_farm_plot(plot_id: StringName, soil_id: StringName, local_position: Vector3) -> Dictionary:
	if not _is_valid_farm_plot_id(str(plot_id)) or _farm_plots.has(plot_id):
		return {"ok": false, "error": "Farm plot ID is invalid or duplicated."}
	if _farming_catalog.get_soil(soil_id) == null or not can_prepare_farm_plot(local_position):
		return {"ok": false, "error": "Farm plot soil or location is invalid."}
	var plot := FarmPlot.new()
	if not plot.configure(plot_id, soil_id, island, _farming_catalog, local_position):
		return {"ok": false, "error": "Farm plot could not be initialized."}
	_farm_plots_root.add_child(plot)
	_farm_plots[plot_id] = plot
	var ordinal: int = _farm_plot_ordinal(plot_id)
	_next_farm_plot_ordinal = maxi(_next_farm_plot_ordinal, ordinal + 1)
	_mark_runtime_state_changed()
	return {"ok": true, "plot_id": plot_id, "plot": plot}


func get_farm_plots() -> Array[FarmPlot]:
	var ids: Array[String] = []
	for plot_id in _farm_plots.keys():
		ids.append(str(plot_id))
	ids.sort()
	var result: Array[FarmPlot] = []
	for plot_id in ids:
		var plot: FarmPlot = _farm_plots[StringName(plot_id)] as FarmPlot
		if is_instance_valid(plot):
			result.append(plot)
	return result


func get_farm_plot(plot_id: StringName) -> FarmPlot:
	return _farm_plots.get(plot_id) as FarmPlot


func remove_farm_plot(plot_id: StringName) -> Dictionary:
	var plot: FarmPlot = get_farm_plot(plot_id)
	if not is_instance_valid(plot):
		return {"ok": false, "error": "Farm plot was not found."}
	if plot.crop_id != &"":
		return {"ok": false, "error": "Remove or harvest the crop before clearing the plot."}
	_farm_plots.erase(plot_id)
	plot.queue_free()
	_mark_runtime_state_changed()
	return {"ok": true, "plot_id": plot_id}


func _is_valid_farm_plot_id(value: String) -> bool:
	var prefix: String = "%s.farmplot." % str(definition.island_id)
	if not value.begins_with(prefix) or value.length() > prefix.length() + 16:
		return false
	var suffix: String = value.trim_prefix(prefix)
	if suffix.is_empty():
		return false
	for character in suffix:
		if not "0123456789".contains(character):
			return false
	return int(suffix) > 0 and int(suffix) <= 9000000000000000


func _farm_plot_ordinal(plot_id: StringName) -> int:
	return int(str(plot_id).trim_prefix("%s.farmplot." % str(definition.island_id)))


func _animal_ordinal(animal_id: StringName) -> int:
	return int(str(animal_id).trim_prefix("%s.animal." % str(definition.island_id)))


func is_valid_animal_id(value: String) -> bool:
	var prefix: String = "%s.animal." % str(definition.island_id)
	if not value.begins_with(prefix) or value.length() > prefix.length() + 16:
		return false
	var suffix: String = value.trim_prefix(prefix)
	if suffix.is_empty():
		return false
	for character in suffix:
		if not "0123456789".contains(character):
			return false
	return int(suffix) > 0 and int(suffix) <= 9000000000000000


func spawn_animal(
	species_id: StringName, local_position: Vector3, stable_id: StringName = &""
) -> Dictionary:
	var animal_definition: AnimalDefinition = _animal_catalog.get_definition(species_id)
	if animal_definition == null or _animals.size() >= 16:
		return {
			"ok": false,
			"error": "Animal species is unknown or the island animal limit was reached."
		}
	var species_count: int = 0
	for existing in get_animals():
		if existing.definition.species_id == species_id:
			species_count += 1
	if species_count >= animal_definition.maximum_instances_per_island:
		return {"ok": false, "error": "This species has reached its per-island limit."}
	var animal_id: StringName = stable_id
	if animal_id == &"":
		animal_id = StringName("%s.animal.%06d" % [str(definition.island_id), _next_animal_ordinal])
		_next_animal_ordinal += 1
	if not is_valid_animal_id(str(animal_id)) or _animals.has(animal_id):
		return {"ok": false, "error": "Stable animal ID is invalid or duplicated."}
	if not is_animal_position_valid(Vector2(local_position.x, local_position.z), animal_id):
		return {"ok": false, "error": "Animal position is outside safe, clear island ground."}
	var animal := FarmAnimal.new()
	if not animal.configure(animal_definition, animal_id, island, local_position):
		return {"ok": false, "error": "Animal could not be initialized."}
	_animals_root.add_child(animal)
	_animals[animal_id] = animal
	_next_animal_ordinal = maxi(_next_animal_ordinal, _animal_ordinal(animal_id) + 1)
	_mark_runtime_state_changed()
	return {"ok": true, "animal_id": animal_id, "animal": animal}


func get_animals() -> Array[FarmAnimal]:
	var ids: Array[String] = []
	for animal_id in _animals.keys():
		ids.append(str(animal_id))
	ids.sort()
	var result: Array[FarmAnimal] = []
	for animal_id in ids:
		var animal: FarmAnimal = _animals[StringName(animal_id)] as FarmAnimal
		if is_instance_valid(animal):
			result.append(animal)
	return result


func get_animal(animal_id: StringName) -> FarmAnimal:
	return _animals.get(animal_id) as FarmAnimal


func get_raincatch_cistern() -> RaincatchCistern:
	return _raincatch_cistern


func get_farm_storage() -> FarmStorageContainer:
	return _farm_storage


func _get_farm_utilities_root() -> Node3D:
	return _farm_utilities_root


func _reset_m5_runtime_state(spawn_authored_animals: bool) -> void:
	_clear_farm_plots()
	_clear_animals()
	_next_farm_plot_ordinal = 1
	_next_animal_ordinal = 1
	_m5_starter_pack_granted = false
	_m5_simulation_elapsed = 0.0
	_m5_dirty_elapsed = 0.0
	_m5_simulation_dirty = false
	_animal_simulation_debt.clear()
	if is_instance_valid(_raincatch_cistern):
		_raincatch_cistern.reset_to_defaults()
	if is_instance_valid(_farm_storage) and is_instance_valid(_farm_storage.inventory):
		_farm_storage.inventory.reset_to_defaults()
	if spawn_authored_animals:
		_spawn_authored_animals()


func _clear_farm_plots() -> void:
	for plot in _farm_plots.values():
		if is_instance_valid(plot):
			(plot as FarmPlot).queue_free()
	_farm_plots.clear()


func _clear_animals() -> void:
	for animal in _animals.values():
		if is_instance_valid(animal):
			(animal as FarmAnimal).queue_free()
	_animals.clear()


func _is_runtime_header_valid(state: Dictionary) -> bool:
	var raw_farm_plots: Variant = state.get("farm_plots", [])
	var raw_next_farm_plot_ordinal: Variant = state.get("next_farm_plot_ordinal", 1)
	var raw_animals: Variant = state.get("animals", [])
	var raw_next_animal_ordinal: Variant = state.get("next_animal_ordinal", 1)
	var raw_starter_pack: Variant = state.get("m5_starter_pack_granted", false)
	if (
		not raw_farm_plots is Array
		or raw_farm_plots.size() > 128
		or not _is_integer_number(raw_next_farm_plot_ordinal)
		or int(raw_next_farm_plot_ordinal) < 1
		or int(raw_next_farm_plot_ordinal) > 9000000000000000
		or not raw_animals is Array
		or raw_animals.size() > 16
		or not _is_integer_number(raw_next_animal_ordinal)
		or int(raw_next_animal_ordinal) < 1
		or int(raw_next_animal_ordinal) > 9000000000000000
		or typeof(raw_starter_pack) != TYPE_BOOL
	):
		return false
	if state.has("raincatch"):
		if (
			not state["raincatch"] is Dictionary
			or not is_instance_valid(_raincatch_cistern)
			or not _raincatch_cistern.can_restore_state(state["raincatch"])
		):
			return false
	if state.has("farm_storage"):
		if (
			not state["farm_storage"] is Dictionary
			or not is_instance_valid(_farm_storage)
			or not _farm_storage.can_restore_state(state["farm_storage"])
		):
			return false
	return true


func _validated_farm_plot_positions(state: Dictionary, structure_states: Array) -> Dictionary:
	var raw_farm_plots: Variant = state.get("farm_plots", [])
	var raw_next_ordinal: Variant = state.get("next_farm_plot_ordinal", 1)
	var positions: Array[Vector2] = []
	var seen_ids: Dictionary = {}
	var largest_ordinal: int = 0
	for plot_state in raw_farm_plots:
		if not plot_state is Dictionary:
			return {"ok": false}
		var raw_plot_id: Variant = plot_state.get("plot_id", null)
		var raw_soil_id: Variant = plot_state.get("soil_id", null)
		var raw_position: Variant = plot_state.get("position", null)
		if (
			typeof(raw_plot_id) != TYPE_STRING
			or not _is_valid_farm_plot_id(str(raw_plot_id))
			or seen_ids.has(raw_plot_id)
			or typeof(raw_soil_id) != TYPE_STRING
			or _farming_catalog.get_soil(StringName(raw_soil_id)) == null
			or not raw_position is Array
			or raw_position.size() != 3
			or not _is_number(raw_position[0])
			or not _is_number(raw_position[1])
			or not _is_number(raw_position[2])
		):
			return {"ok": false}
		var local_position := Vector3(
			float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
		)
		var plot_id: StringName = StringName(raw_plot_id)
		var soil_id: StringName = StringName(raw_soil_id)
		var candidate := FarmPlot.new()
		var candidate_is_valid: bool = candidate.configure(
			plot_id, soil_id, island, _farming_catalog, local_position
		)
		if candidate_is_valid:
			candidate_is_valid = candidate.can_restore_state(plot_state)
		candidate.free()
		if (
			not candidate_is_valid
			or not _farm_plot_state_position_clear(
				Vector2(local_position.x, local_position.z), positions, structure_states
			)
		):
			return {"ok": false}
		positions.append(Vector2(local_position.x, local_position.z))
		seen_ids[raw_plot_id] = true
		largest_ordinal = maxi(largest_ordinal, _farm_plot_ordinal(plot_id))
	if int(raw_next_ordinal) <= largest_ordinal:
		return {"ok": false}
	return {"ok": true, "positions": positions}


func _validate_animal_states(
	state: Dictionary, farm_plot_positions: Array[Vector2], structure_states: Array
) -> bool:
	var raw_animals: Variant = state.get("animals", [])
	var raw_next_ordinal: Variant = state.get("next_animal_ordinal", 1)
	var animal_positions: Array[Vector2] = []
	var seen_ids: Dictionary = {}
	var species_counts: Dictionary = {}
	var largest_ordinal: int = 0
	for animal_state in raw_animals:
		if not animal_state is Dictionary:
			return false
		var raw_animal_id: Variant = animal_state.get("animal_id", null)
		var raw_species_id: Variant = animal_state.get("species_id", null)
		var raw_position: Variant = animal_state.get("position", null)
		if (
			typeof(raw_animal_id) != TYPE_STRING
			or not is_valid_animal_id(str(raw_animal_id))
			or seen_ids.has(raw_animal_id)
			or typeof(raw_species_id) != TYPE_STRING
			or not raw_position is Array
			or raw_position.size() != 3
			or not _is_number(raw_position[0])
			or not _is_number(raw_position[1])
			or not _is_number(raw_position[2])
		):
			return false
		var animal_id: StringName = StringName(raw_animal_id)
		var species_id: StringName = StringName(raw_species_id)
		var animal_definition: AnimalDefinition = _animal_catalog.get_definition(species_id)
		if (
			animal_definition == null
			or not FarmAnimal.is_state_payload_valid(animal_state, animal_id, animal_definition)
		):
			return false
		var local_position := Vector3(
			float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
		)
		var horizontal_position := Vector2(local_position.x, local_position.z)
		if (
			absf(local_position.y - _surface_height(local_position.x, local_position.z)) > 0.2
			or not _animal_state_position_clear(
				horizontal_position, farm_plot_positions, animal_positions, structure_states
			)
		):
			return false
		animal_positions.append(horizontal_position)
		seen_ids[raw_animal_id] = true
		species_counts[species_id] = int(species_counts.get(species_id, 0)) + 1
		if int(species_counts[species_id]) > animal_definition.maximum_instances_per_island:
			return false
		largest_ordinal = maxi(largest_ordinal, _animal_ordinal(animal_id))
	return int(raw_next_ordinal) > largest_ordinal


func _farm_plot_state_position_clear(
	local_position: Vector2, existing_positions: Array[Vector2], structure_states: Array
) -> bool:
	for existing_position in existing_positions:
		if local_position.distance_to(existing_position) < 1.85:
			return false
	if (
		is_instance_valid(_raincatch_cistern)
		and (
			local_position.distance_to(
				Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z)
			)
			< 2.0
		)
	):
		return false
	if (
		is_instance_valid(_farm_storage)
		and (
			local_position.distance_to(Vector2(_farm_storage.position.x, _farm_storage.position.z))
			< 1.8
		)
	):
		return false
	for structure_state in structure_states:
		var building: BuildingDefinition = _building_catalog.get_definition(
			StringName(str(structure_state.get("building_id", "")))
		)
		var position_data: Array = structure_state.get("position", [])
		if building == null or position_data.size() != 3:
			return false
		var footprint: Vector2 = building.footprint
		if int(structure_state.get("rotation_steps", 0)) % 2 == 1:
			footprint = Vector2(footprint.y, footprint.x)
		var delta: Vector2 = (
			local_position - Vector2(float(position_data[0]), float(position_data[2]))
		)
		if absf(delta.x) < footprint.x * 0.5 + 0.95 and absf(delta.y) < footprint.y * 0.5 + 0.95:
			return false
	return true


func _animal_state_position_clear(
	local_position: Vector2,
	farm_plot_positions: Array[Vector2],
	animal_positions: Array[Vector2],
	structure_states: Array
) -> bool:
	var extents: Vector2 = definition.half_extents
	if Vector2(local_position.x / extents.x, local_position.y / extents.y).length() > 0.87:
		return false
	for plot_position in farm_plot_positions:
		if local_position.distance_to(plot_position) < 1.8:
			return false
	for animal_position in animal_positions:
		if local_position.distance_to(animal_position) < 1.2:
			return false
	if (
		is_instance_valid(_raincatch_cistern)
		and (
			local_position.distance_to(
				Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z)
			)
			< 1.5
		)
	):
		return false
	if (
		is_instance_valid(_farm_storage)
		and (
			local_position.distance_to(Vector2(_farm_storage.position.x, _farm_storage.position.z))
			< 1.3
		)
	):
		return false
	for structure_state in structure_states:
		var building: BuildingDefinition = _building_catalog.get_definition(
			StringName(str(structure_state.get("building_id", "")))
		)
		var position_data: Array = structure_state.get("position", [])
		if building == null or position_data.size() != 3:
			return false
		var footprint: Vector2 = building.footprint
		if int(structure_state.get("rotation_steps", 0)) % 2 == 1:
			footprint = Vector2(footprint.y, footprint.x)
		var delta: Vector2 = (
			local_position - Vector2(float(position_data[0]), float(position_data[2]))
		)
		if absf(delta.x) < footprint.x * 0.5 + 0.55 and absf(delta.y) < footprint.y * 0.5 + 0.55:
			return false
	return true


func _structure_states_overlap_farm_utilities(structure_states: Array) -> bool:
	for structure_state in structure_states:
		if not structure_state is Dictionary:
			return true
		var building: BuildingDefinition = _building_catalog.get_definition(
			StringName(str(structure_state.get("building_id", "")))
		)
		var position_data: Variant = structure_state.get("position", null)
		if building == null or not position_data is Array or position_data.size() != 3:
			return true
		var half_footprint: Vector2 = building.footprint * 0.5
		if int(structure_state.get("rotation_steps", 0)) % 2 == 1:
			half_footprint = Vector2(half_footprint.y, half_footprint.x)
		var center := Vector2(float(position_data[0]), float(position_data[2]))
		if (
			is_instance_valid(_raincatch_cistern)
			and _horizontal_footprints_overlap(
				center,
				half_footprint,
				Vector2(_raincatch_cistern.position.x, _raincatch_cistern.position.z),
				Vector2(0.9, 0.65)
			)
		):
			return true
		if (
			is_instance_valid(_farm_storage)
			and _horizontal_footprints_overlap(
				center,
				half_footprint,
				Vector2(_farm_storage.position.x, _farm_storage.position.z),
				Vector2(0.6, 0.45)
			)
		):
			return true
	return false


func _get_player_inventory() -> InventorySystem:
	if not is_instance_valid(island):
		return null
	var player: Node = island.get_tree().get_first_node_in_group("player_character")
	return player.get_node_or_null("Inventory") as InventorySystem if player != null else null


func _get_placed_structures() -> Array[PlacedStructure]:
	return island.get_placed_structures() if is_instance_valid(island) else []


func _surface_height(x: float, z: float) -> float:
	return island.get_surface_height(x, z) if is_instance_valid(island) else 0.0


func _mark_runtime_state_changed() -> void:
	if is_instance_valid(island):
		island.mark_runtime_state_changed()


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
