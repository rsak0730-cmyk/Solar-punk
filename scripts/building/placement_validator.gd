class_name BuildingPlacementValidator
extends RefCounted

const MAX_PERSISTED_STRUCTURES: int = 256
const MAX_STRUCTURE_ORDINAL: int = 9000000000000000
const NUMERIC_ID_CHARACTERS: String = "0123456789"

var _island: Node3D
var _catalog: BuildingCatalog
var _terrain_collision_body: StaticBody3D


func configure(
	island: Node3D, catalog: BuildingCatalog, terrain_collision_body: StaticBody3D
) -> bool:
	if island == null or catalog == null or catalog.size() == 0 or terrain_collision_body == null:
		return false
	_island = island
	_catalog = catalog
	_terrain_collision_body = terrain_collision_body
	return true


func is_structure_id_valid(value: String) -> bool:
	if not is_instance_valid(_island):
		return false
	var island_definition: IslandDefinition = _island.get("definition") as IslandDefinition
	if island_definition == null:
		return false
	var prefix: String = "%s.structure." % str(island_definition.island_id)
	if not value.begins_with(prefix) or value.length() > prefix.length() + 16:
		return false
	var suffix: String = value.trim_prefix(prefix)
	if suffix.is_empty():
		return false
	for character in suffix:
		if not NUMERIC_ID_CHARACTERS.contains(character):
			return false
	return int(suffix) > 0 and int(suffix) <= MAX_STRUCTURE_ORDINAL


func can_place_structure(
	building: BuildingDefinition,
	local_position: Vector3,
	rotation_steps: int,
	existing_structures: Array[PlacedStructure],
	ignore_structure_id: StringName = &"",
	ignore_existing_structures: bool = false
) -> Dictionary:
	if building == null or not building.is_valid():
		return {"ok": false, "error": "Building definition is invalid."}
	if rotation_steps < 0 or rotation_steps > 3:
		return {
			"ok": false, "error": "Building rotation must be a quarter-turn from zero to three."
		}
	var surface_result: Dictionary = _validate_placement_surface(
		building, local_position, rotation_steps
	)
	if not bool(surface_result.get("ok", false)):
		return surface_result
	if not ignore_existing_structures and existing_structures.size() >= MAX_PERSISTED_STRUCTURES:
		return {"ok": false, "error": "This island has reached its structure limit."}
	if not ignore_existing_structures:
		for existing in existing_structures:
			if existing.structure_id == ignore_structure_id or existing.definition == null:
				continue
			if _structures_overlap(
				building,
				local_position,
				rotation_steps,
				existing.definition,
				existing.position,
				existing.rotation_steps
			):
				return {"ok": false, "error": "This footprint overlaps another placed structure."}
	if _island is IslandScene:
		var farm_runtime: IslandFarmRuntime = (_island as IslandScene).get_farm_runtime()
		if (
			farm_runtime != null
			and not farm_runtime.can_place_building(building, local_position, rotation_steps)
		):
			return {
				"ok": false,
				"error": "This footprint overlaps farm plots, animals, or farm utilities."
			}
	if _overlaps_world_obstacle(building, local_position, rotation_steps):
		return {"ok": false, "error": "This footprint is blocked by terrain or island scenery."}
	return {"ok": true}


func validate_structure_states(raw_structures: Array, next_ordinal: int) -> bool:
	if (
		raw_structures.size() > MAX_PERSISTED_STRUCTURES
		or next_ordinal < 1
		or next_ordinal > MAX_STRUCTURE_ORDINAL
	):
		return false
	var seen_ids: Dictionary = {}
	var candidates: Array[Dictionary] = []
	for raw_state in raw_structures:
		if not raw_state is Dictionary:
			return false
		var structure_state: Dictionary = raw_state
		if (
			structure_state.size() != 5
			or not structure_state.has("structure_id")
			or not structure_state.has("building_id")
			or not structure_state.has("position")
			or not structure_state.has("rotation_steps")
			or not structure_state.has("placement_mode")
		):
			return false
		var raw_structure_id: Variant = structure_state["structure_id"]
		var raw_building_id: Variant = structure_state["building_id"]
		var raw_position: Variant = structure_state["position"]
		var raw_rotation: Variant = structure_state["rotation_steps"]
		var raw_mode: Variant = structure_state["placement_mode"]
		if (
			typeof(raw_structure_id) != TYPE_STRING
			or not is_structure_id_valid(str(raw_structure_id))
			or seen_ids.has(raw_structure_id)
			or typeof(raw_building_id) != TYPE_STRING
			or typeof(raw_mode) != TYPE_STRING
			or raw_mode not in ["free", "grid"]
			or not _is_integer_number(raw_rotation)
			or int(raw_rotation) < 0
			or int(raw_rotation) > 3
			or not raw_position is Array
			or raw_position.size() != 3
		):
			return false
		var structure_suffix: String = str(raw_structure_id).trim_prefix(
			"%s.structure." % str((_island.get("definition") as IslandDefinition).island_id)
		)
		if int(structure_suffix) >= next_ordinal:
			return false
		if (
			not _is_number(raw_position[0])
			or not _is_number(raw_position[1])
			or not _is_number(raw_position[2])
		):
			return false
		var building: BuildingDefinition = _catalog.get_definition(StringName(raw_building_id))
		if building == null:
			return false
		var local_position := Vector3(
			float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
		)
		var surface_result: Dictionary = _validate_placement_surface(
			building, local_position, int(raw_rotation)
		)
		if (
			not bool(surface_result.get("ok", false))
			or _overlaps_world_obstacle(building, local_position, int(raw_rotation))
		):
			return false
		seen_ids[raw_structure_id] = true
		(
			candidates
			. append(
				{
					"building": building,
					"position": local_position,
					"rotation_steps": int(raw_rotation),
				}
			)
		)
	for first_index in range(candidates.size()):
		for second_index in range(first_index + 1, candidates.size()):
			var first: Dictionary = candidates[first_index]
			var second: Dictionary = candidates[second_index]
			if _structures_overlap(
				first["building"],
				first["position"],
				int(first["rotation_steps"]),
				second["building"],
				second["position"],
				int(second["rotation_steps"])
			):
				return false
	return true


func _validate_placement_surface(
	building: BuildingDefinition, local_position: Vector3, rotation_steps: int
) -> Dictionary:
	if (
		not is_instance_valid(_island)
		or not _island.is_inside_tree()
		or not _is_number(local_position.x)
		or not _is_number(local_position.y)
		or not _is_number(local_position.z)
	):
		return {
			"ok": false,
			"error": "Island terrain is not ready or placement coordinates are invalid."
		}
	var surface_center: float = float(
		_island.call("get_surface_height", local_position.x, local_position.z)
	)
	if absf(local_position.y - surface_center) > 0.12:
		return {"ok": false, "error": "Structures must rest directly on the island surface."}
	var island_definition: IslandDefinition = _island.get("definition") as IslandDefinition
	if island_definition == null:
		return {"ok": false, "error": "Island definition is unavailable."}
	var extents: Vector2 = island_definition.half_extents
	var center: Vector2 = Vector2(local_position.x, local_position.z)
	if Vector2(center.x / extents.x, center.y / extents.y).length() > 0.90:
		return {"ok": false, "error": "Placement is too close to the island edge."}
	var half_size: Vector2 = building.footprint * 0.5 - Vector2.ONE * 0.04
	var minimum_height: float = INF
	var maximum_height: float = -INF
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var corner_offset: Vector2 = _rotate_footprint_point(
				Vector2(half_size.x * x_sign, half_size.y * z_sign), rotation_steps
			)
			var corner: Vector2 = center + corner_offset
			if Vector2(corner.x / extents.x, corner.y / extents.y).length() > 0.90:
				return {
					"ok": false,
					"error": "The whole building footprint must fit on safe island ground."
				}
			var corner_height: float = float(_island.call("get_surface_height", corner.x, corner.y))
			minimum_height = minf(minimum_height, corner_height)
			maximum_height = maxf(maximum_height, corner_height)
	if maximum_height - minimum_height > building.maximum_surface_variation:
		return {"ok": false, "error": "The ground is too uneven for this structure."}
	return {"ok": true}


func _rotate_footprint_point(point: Vector2, rotation_steps: int) -> Vector2:
	match posmod(rotation_steps, 4):
		1:
			return Vector2(point.y, -point.x)
		2:
			return Vector2(-point.x, -point.y)
		3:
			return Vector2(-point.y, point.x)
		_:
			return point


func _structures_overlap(
	first_definition: BuildingDefinition,
	first_position: Vector3,
	first_rotation: int,
	second_definition: BuildingDefinition,
	second_position: Vector3,
	second_rotation: int
) -> bool:
	if (
		first_position.y + first_definition.collision_height <= second_position.y + 0.02
		or second_position.y + second_definition.collision_height <= first_position.y + 0.02
	):
		return false
	var first_center := Vector2(first_position.x, first_position.z)
	var second_center := Vector2(second_position.x, second_position.z)
	var center_delta: Vector2 = second_center - first_center
	var first_half: Vector2 = first_definition.footprint * 0.5
	var second_half: Vector2 = second_definition.footprint * 0.5
	var first_x_axis: Vector2 = _rotate_footprint_point(Vector2.RIGHT, first_rotation)
	var first_z_axis: Vector2 = _rotate_footprint_point(Vector2.DOWN, first_rotation)
	var second_x_axis: Vector2 = _rotate_footprint_point(Vector2.RIGHT, second_rotation)
	var second_z_axis: Vector2 = _rotate_footprint_point(Vector2.DOWN, second_rotation)
	for axis in [first_x_axis, first_z_axis, second_x_axis, second_z_axis]:
		var first_radius: float = (
			first_half.x * absf(first_x_axis.dot(axis))
			+ first_half.y * absf(first_z_axis.dot(axis))
		)
		var second_radius: float = (
			second_half.x * absf(second_x_axis.dot(axis))
			+ second_half.y * absf(second_z_axis.dot(axis))
		)
		if absf(center_delta.dot(axis)) >= first_radius + second_radius - 0.035:
			return false
	return true


func _overlaps_world_obstacle(
	building: BuildingDefinition, local_position: Vector3, rotation_steps: int
) -> bool:
	if (
		not is_instance_valid(_island)
		or not _island.is_inside_tree()
		or _island.get_world_3d() == null
	):
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(
		maxf(0.1, building.footprint.x - 0.12),
		maxf(0.1, building.collision_height - 0.12),
		maxf(0.1, building.footprint.y - 0.12)
	)
	query.shape = shape
	var query_center := local_position + Vector3.UP * (building.collision_height * 0.5)
	query.transform = Transform3D(
		Basis(Vector3.UP, float(rotation_steps) * PI * 0.5), _island.to_global(query_center)
	)
	query.collision_mask = 1
	query.exclude = [_terrain_collision_body.get_rid()]
	query.collide_with_areas = false
	return not _island.get_world_3d().direct_space_state.intersect_shape(query, 24).is_empty()


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
