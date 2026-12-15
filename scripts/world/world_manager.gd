class_name WorldManager
extends Node3D

signal island_loaded(island_id: StringName, display_name: String)
signal island_unloaded(island_id: StringName)
signal active_island_changed(island_id: StringName)
signal world_state_changed

const SAVE_SCHEMA_VERSION: int = 1
const PLAYER_GROUP: StringName = &"player_character"

@export var starting_island_scene: PackedScene
@export var starting_island_origin: Vector3 = Vector3(0.0, 18.0, 0.0)
@export var island_spacing: Vector3 = Vector3(88.0, 0.0, 0.0)

var _loaded_islands: Dictionary = {}
var _island_scene_catalog: Dictionary = {}
var _island_origin_catalog: Dictionary = {}
var _runtime_state_cache: Dictionary = {}
var _discovered_island_ids: Dictionary = {}
var _active_island_id: StringName = &""
var _next_island_ordinal: int = 0

@onready var _loaded_islands_root: Node3D = $LoadedIslands


func _ready() -> void:
	if starting_island_scene == null:
		push_error("WorldManager requires a starting island scene.")
		return
	var starting_id: StringName = load_island(starting_island_scene, true)
	if str(starting_id).is_empty():
		push_error("WorldManager could not load the configured starting island.")


func get_active_island() -> IslandScene:
	return _loaded_islands.get(_active_island_id) as IslandScene


func get_island(island_id: StringName) -> IslandScene:
	return _loaded_islands.get(island_id) as IslandScene


func get_active_island_id() -> StringName:
	return _active_island_id


func get_loaded_island_ids() -> Array[StringName]:
	var string_ids: Array[String] = []
	for island_id in _loaded_islands.keys():
		string_ids.append(str(island_id))
	string_ids.sort()
	var result: Array[StringName] = []
	for island_id in string_ids:
		result.append(StringName(island_id))
	return result


func get_island_scene(island_id: StringName) -> PackedScene:
	return _island_scene_catalog.get(island_id) as PackedScene


func get_active_spawn_transform() -> Transform3D:
	var island: IslandScene = get_active_island()
	return island.get_world_spawn_transform() if island != null else global_transform


func place_player_at_active_spawn(player: Node3D = null) -> bool:
	var island: IslandScene = get_active_island()
	if island == null:
		return false
	var target_player: Node3D = player
	if target_player == null:
		target_player = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	if target_player == null:
		return false
	target_player.global_transform = island.get_world_spawn_transform()
	if target_player is CharacterBody3D:
		(target_player as CharacterBody3D).velocity = Vector3.ZERO
	return true


func is_position_within_active_island(world_position: Vector3) -> bool:
	var island: IslandScene = get_active_island()
	return island != null and island.contains_world_position(world_position)


func load_island(
	scene: PackedScene, make_active: bool = true, island_id_override: StringName = &""
) -> StringName:
	if scene == null:
		return &""
	var instance: Node = scene.instantiate()
	var island: IslandScene = instance as IslandScene
	if island == null or island.definition == null:
		if is_instance_valid(instance):
			instance.queue_free()
		return &""
	if not str(island_id_override).is_empty():
		var runtime_definition: IslandDefinition = (
			island.definition.duplicate(true) as IslandDefinition
		)
		if runtime_definition == null:
			island.queue_free()
			return &""
		runtime_definition.island_id = island_id_override
		island.definition = runtime_definition
	if not island.definition.is_valid():
		island.queue_free()
		return &""
	var island_id: StringName = island.definition.island_id
	if _loaded_islands.has(island_id):
		island.queue_free()
		return &""
	if _island_origin_catalog.has(island_id):
		island.position = _island_origin_catalog[island_id]
	else:
		island.position = _origin_for_next_island()
		_island_origin_catalog[island_id] = island.position
		_next_island_ordinal += 1
	_loaded_islands_root.add_child(island)
	_loaded_islands[island_id] = island
	_island_scene_catalog[island_id] = scene
	island.player_returned_to_spawn.connect(_on_island_player_returned_to_spawn)
	island.runtime_state_changed.connect(
		Callable(self, "_on_island_runtime_state_changed").bind(island_id)
	)
	if _runtime_state_cache.has(island_id):
		var cached_state: Variant = _runtime_state_cache[island_id]
		if (
			not island.can_restore_runtime_state(cached_state)
			or not island.restore_runtime_state(cached_state)
		):
			push_error("Cached runtime state could not be restored for island %s." % island_id)
			_loaded_islands.erase(island_id)
			_loaded_islands_root.remove_child(island)
			island.queue_free()
			return &""
	island_loaded.emit(island_id, island.definition.display_name)
	if make_active:
		set_active_island(island_id)
	return island_id


func set_active_island(island_id: StringName, move_player: bool = true) -> bool:
	if not _loaded_islands.has(island_id):
		return false
	var changed: bool = _active_island_id != island_id
	_active_island_id = island_id
	_discovered_island_ids[island_id] = true
	if move_player:
		place_player_at_active_spawn()
	if changed:
		active_island_changed.emit(island_id)
		world_state_changed.emit()
	return true


func unload_island(island_id: StringName) -> bool:
	if not _loaded_islands.has(island_id):
		return false
	if _loaded_islands.size() <= 1:
		return false
	if island_id == _active_island_id:
		for candidate_id in _loaded_islands.keys():
			if candidate_id != island_id:
				set_active_island(StringName(str(candidate_id)))
				break
	var island: IslandScene = _loaded_islands[island_id] as IslandScene
	if is_instance_valid(island):
		_runtime_state_cache[island_id] = island.serialize_runtime_state()
	_loaded_islands.erase(island_id)
	island_unloaded.emit(island_id)
	if is_instance_valid(island):
		if island.get_parent() != null:
			island.get_parent().remove_child(island)
		island.queue_free()
	world_state_changed.emit()
	return true


func reload_island(island_id: StringName, make_active: bool = true) -> bool:
	if _loaded_islands.has(island_id):
		return set_active_island(island_id) if make_active else true
	var scene: PackedScene = get_island_scene(island_id)
	if scene == null:
		return false
	return not str(load_island(scene, make_active, island_id)).is_empty()


func serialize_state() -> Dictionary:
	var discovered_ids: Array[String] = []
	for island_id in _discovered_island_ids.keys():
		discovered_ids.append(str(island_id))
	discovered_ids.sort()
	var active_descriptor: Dictionary = {}
	var active_island: IslandScene = get_active_island()
	if active_island != null:
		active_descriptor = {
			"island_id": str(active_island.definition.island_id),
			"content_type": str(active_island.definition.content_type),
			"seed": active_island.definition.seed,
			"generator_version": active_island.definition.generator_version,
			"runtime_state": active_island.serialize_runtime_state(),
		}
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"active_island_id": str(_active_island_id),
		"discovered_island_ids": discovered_ids,
		"active_island": active_descriptor,
	}


func can_restore_state(state: Variant) -> bool:
	return bool(_build_restore_plan(state).get("ok", false))


func restore_state(state: Dictionary) -> bool:
	var plan: Dictionary = _build_restore_plan(state)
	if not bool(plan.get("ok", false)):
		return false
	var requested_active_id: StringName = plan["active_island_id"]
	var active_island: IslandScene = plan["active_island"]
	if bool(plan["has_runtime_state"]):
		var runtime_state: Dictionary = plan["runtime_state"]
		if not active_island.restore_runtime_state(runtime_state):
			return false
		_runtime_state_cache[requested_active_id] = runtime_state.duplicate(true)
	else:
		active_island.reset_runtime_state()
		_runtime_state_cache[requested_active_id] = active_island.serialize_runtime_state()
	_discovered_island_ids = plan["discovered_island_ids"]
	var active_island_changed_by_restore: bool = _active_island_id != requested_active_id
	_active_island_id = requested_active_id
	if active_island_changed_by_restore:
		active_island_changed.emit(requested_active_id)
	return true


func _build_restore_plan(state: Variant) -> Dictionary:
	if not state is Dictionary:
		return {"ok": false, "error": "World state is not an object."}
	var raw_schema: Variant = state.get("schema_version", null)
	var raw_active_id: Variant = state.get("active_island_id", null)
	var raw_discovered: Variant = state.get("discovered_island_ids", [])
	if not _is_integer_number(raw_schema) or int(raw_schema) != SAVE_SCHEMA_VERSION:
		return {"ok": false, "error": "World state schema version is unsupported."}
	if typeof(raw_active_id) != TYPE_STRING or str(raw_active_id).strip_edges().is_empty():
		return {"ok": false, "error": "World active island ID is missing or invalid."}
	var requested_active_id: StringName = StringName(raw_active_id)
	if not _loaded_islands.has(requested_active_id) or not raw_discovered is Array:
		return {"ok": false, "error": "World state references an unavailable island."}
	var candidate_discovered: Dictionary = {}
	for raw_id in raw_discovered:
		if typeof(raw_id) != TYPE_STRING or str(raw_id).strip_edges().is_empty():
			return {"ok": false, "error": "Discovered island IDs are invalid."}
		candidate_discovered[StringName(raw_id)] = true
	var active_island: IslandScene = _loaded_islands[requested_active_id] as IslandScene
	if active_island == null:
		return {"ok": false, "error": "World state references an invalid island."}
	# M2 stored stable world identity only; M3 adds a runtime descriptor and resource state.
	var has_runtime_state: bool = false
	var runtime_state: Variant = {}
	if state.has("active_island"):
		var descriptor: Variant = state.get("active_island", null)
		if not descriptor is Dictionary:
			return {"ok": false, "error": "Active island descriptor is invalid."}
		if not _descriptor_matches(descriptor, active_island.definition):
			return {"ok": false, "error": "Active island descriptor does not match this build."}
		has_runtime_state = descriptor.has("runtime_state")
		runtime_state = descriptor.get("runtime_state", {})
		if has_runtime_state and not active_island.can_restore_runtime_state(runtime_state):
			return {"ok": false, "error": "Island runtime state is invalid."}
	candidate_discovered[requested_active_id] = true
	return {
		"ok": true,
		"active_island_id": requested_active_id,
		"active_island": active_island,
		"discovered_island_ids": candidate_discovered,
		"has_runtime_state": has_runtime_state,
		"runtime_state": runtime_state if has_runtime_state else {},
	}


func _descriptor_matches(descriptor: Dictionary, island_definition: IslandDefinition) -> bool:
	if island_definition == null:
		return false
	var raw_seed: Variant = descriptor.get("seed", null)
	var raw_generator_version: Variant = descriptor.get("generator_version", null)
	return (
		str(descriptor.get("island_id", "")) == str(island_definition.island_id)
		and str(descriptor.get("content_type", "")) == str(island_definition.content_type)
		and _is_integer_number(raw_seed)
		and int(raw_seed) == island_definition.seed
		and _is_integer_number(raw_generator_version)
		and int(raw_generator_version) == island_definition.generator_version
	)


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number


func _origin_for_next_island() -> Vector3:
	if _next_island_ordinal == 0:
		return starting_island_origin
	return starting_island_origin + island_spacing * float(_next_island_ordinal)


func _on_island_player_returned_to_spawn(_island_id: StringName) -> void:
	world_state_changed.emit()


func _on_island_runtime_state_changed(island_id: StringName) -> void:
	var island: IslandScene = _loaded_islands.get(island_id) as IslandScene
	if island != null:
		_runtime_state_cache[island_id] = island.serialize_runtime_state()
	world_state_changed.emit()
