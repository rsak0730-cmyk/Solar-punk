class_name IslandFishingRuntime
extends Node

const FISHING_RUNTIME_STATE_VERSION: int = 1
const SAVE_DIRTY_INTERVAL_SECONDS: float = 8.0
const MAX_FRAME_SIMULATION_SECONDS: float = 5.0

var island: IslandScene
var catalog: FishingCatalog = FishingCatalog.new()
var _spots: Dictionary = {}
var _spots_root: Node3D
var _dirty_elapsed: float = 0.0
var _simulation_dirty: bool = false


func configure(owner: IslandScene, spots_root: Node3D) -> bool:
	if owner == null or owner.definition == null or spots_root == null:
		return false
	island = owner
	_spots_root = spots_root
	if not catalog.load_default_definitions():
		return false
	_spots.clear()
	for location in catalog.get_definitions():
		if not _is_location_valid(location):
			return false
		var local_position := Vector3(
			location.local_position.x,
			island.get_surface_height(location.local_position.x, location.local_position.y),
			location.local_position.y
		)
		var spot_id: StringName = StringName(
			(
				"%s.fishing.%s"
				% [
					str(island.definition.island_id),
					str(location.location_id).trim_prefix("solarworld.fishing_location.")
				]
			)
		)
		var spot := FishingSpot.new()
		if not spot.configure(location, spot_id, island, local_position):
			return false
		spot.name = (
			"FishingSpot_%s" % str(location.location_id).trim_prefix("solarworld.fishing_location.")
		)
		_spots_root.add_child(spot)
		_spots[spot_id] = spot
	return not _spots.is_empty()


func get_spots() -> Array[FishingSpot]:
	var ids: Array[String] = []
	for spot_id in _spots.keys():
		ids.append(str(spot_id))
	ids.sort()
	var result: Array[FishingSpot] = []
	for spot_id in ids:
		var spot: FishingSpot = _spots[StringName(spot_id)] as FishingSpot
		if is_instance_valid(spot):
			result.append(spot)
	return result


func get_spot(spot_id: StringName) -> FishingSpot:
	return _spots.get(spot_id) as FishingSpot


func simulate(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not is_instance_valid(island):
		return
	var bounded_delta: float = minf(delta, MAX_FRAME_SIMULATION_SECONDS)
	_dirty_elapsed += bounded_delta
	for spot in get_spots():
		_simulation_dirty = spot.advance_time(bounded_delta) or _simulation_dirty
	if _simulation_dirty and _dirty_elapsed >= SAVE_DIRTY_INTERVAL_SECONDS:
		_simulation_dirty = false
		_dirty_elapsed = 0.0
		island.mark_runtime_state_changed()


func serialize_state() -> Dictionary:
	var spot_states: Array[Dictionary] = []
	for spot in get_spots():
		spot_states.append(spot.serialize_state())
	return {"schema_version": FISHING_RUNTIME_STATE_VERSION, "spots": spot_states}


func can_restore_state(state: Variant) -> bool:
	if state is Dictionary and state.is_empty():
		return true
	if not state is Dictionary or state.size() != 2:
		return false
	var raw_spots: Variant = state.get("spots", null)
	if (
		not RuntimeValueValidator.is_integer(state.get("schema_version", null))
		or int(state["schema_version"]) != FISHING_RUNTIME_STATE_VERSION
		or not raw_spots is Array
		or raw_spots.size() != _spots.size()
	):
		return false
	var seen: Dictionary = {}
	for spot_state in raw_spots:
		if not spot_state is Dictionary:
			return false
		var raw_id: Variant = spot_state.get("spot_id", null)
		if typeof(raw_id) != TYPE_STRING or seen.has(raw_id):
			return false
		var spot: FishingSpot = get_spot(StringName(raw_id))
		if spot == null or not spot.can_restore_state(spot_state):
			return false
		seen[raw_id] = true
	return seen.size() == _spots.size()


func restore_state(state: Variant) -> bool:
	if not can_restore_state(state):
		return false
	if state is Dictionary and state.is_empty():
		reset_runtime_state()
		return true
	for spot_state in state["spots"]:
		var spot: FishingSpot = get_spot(StringName(spot_state["spot_id"]))
		if not spot.restore_state(spot_state):
			return false
	_dirty_elapsed = 0.0
	_simulation_dirty = false
	return true


func reset_runtime_state() -> void:
	for spot in get_spots():
		spot.reset_to_defaults()
	_dirty_elapsed = 0.0
	_simulation_dirty = false


func _is_location_valid(location: FishingLocationDefinition) -> bool:
	if location == null or not location.is_valid():
		return false
	var extents: Vector2 = island.definition.half_extents
	var normalized: Vector2 = Vector2(
		location.local_position.x / extents.x, location.local_position.y / extents.y
	)
	var surface_position := Vector3(
		location.local_position.x,
		island.get_surface_height(location.local_position.x, location.local_position.y),
		location.local_position.y
	)
	return (
		normalized.length() <= 0.84
		and island.contains_world_position(island.to_global(surface_position), 0.84)
	)
