class_name AutomationPersistenceValidator
extends RefCounted

const INVENTORY_SCRIPT: Script = preload("res://scripts/inventory/inventory_system.gd")
const ITEM_PATHS: Array[String] = AutomationStorage.STORAGE_ITEM_PATHS

var island: IslandScene
var building_catalog: BuildingCatalog
var fishing_runtime: IslandFishingRuntime


func configure(owner: IslandScene, catalog: BuildingCatalog, fishing: IslandFishingRuntime) -> bool:
	if owner == null or catalog == null or fishing == null:
		return false
	island = owner
	building_catalog = catalog
	fishing_runtime = fishing
	return true


func can_restore_state(
	state: Variant, structure_states: Variant, task_owner_id: StringName
) -> bool:
	if not structure_states is Array:
		return false
	var manifest: Dictionary = _build_structure_manifest(structure_states)
	if not bool(manifest.get("ok", false)):
		return false
	if state is Dictionary and state.is_empty():
		return int(manifest["automation_structure_count"]) == 0
	if (
		not state is Dictionary
		or state.size() != 4
		or not RuntimeValueValidator.is_integer(state.get("schema_version", null))
		or int(state["schema_version"]) != AutomationContract.AUTOMATION_SCHEMA_VERSION
	):
		return false
	var raw_depots: Variant = state.get("depots", null)
	var raw_jobs: Variant = state.get("jobs", null)
	var raw_sprinklers: Variant = state.get("sprinklers", null)
	if (
		not raw_depots is Array
		or raw_depots.size() != manifest["depots"].size()
		or not raw_jobs is Array
		or raw_jobs.size() > manifest["drones"].size()
		or not raw_sprinklers is Array
		or raw_sprinklers.size() != manifest["sprinklers"].size()
	):
		return false
	var saved_depots: Dictionary = {}
	for depot_state in raw_depots:
		if not depot_state is Dictionary:
			return false
		var raw_id: Variant = depot_state.get("structure_id", null)
		if (
			typeof(raw_id) != TYPE_STRING
			or not manifest["depots"].has(raw_id)
			or saved_depots.has(raw_id)
			or not _depot_state_is_valid(depot_state, StringName(raw_id))
		):
			return false
		saved_depots[raw_id] = true
	if saved_depots.size() != manifest["depots"].size():
		return false
	var saved_jobs: Dictionary = {}
	for job_state in raw_jobs:
		if not job_state is Dictionary or job_state.size() != 15:
			return false
		var raw_id: Variant = job_state.get("structure_id", null)
		if (
			typeof(raw_id) != TYPE_STRING
			or not manifest["drones"].has(raw_id)
			or saved_jobs.has(raw_id)
			or not _job_state_is_valid(job_state, manifest, saved_depots, task_owner_id)
		):
			return false
		saved_jobs[raw_id] = true
	var saved_sprinklers: Dictionary = {}
	for sprinkler_state in raw_sprinklers:
		if not sprinkler_state is Dictionary or sprinkler_state.size() != 7:
			return false
		var raw_id: Variant = sprinkler_state.get("structure_id", null)
		if (
			typeof(raw_id) != TYPE_STRING
			or not manifest["sprinklers"].has(raw_id)
			or saved_sprinklers.has(raw_id)
			or not _sprinkler_state_is_valid(sprinkler_state, task_owner_id)
		):
			return false
		saved_sprinklers[raw_id] = true
	return saved_sprinklers.size() == manifest["sprinklers"].size()


func _build_structure_manifest(structure_states: Array) -> Dictionary:
	var manifest: Dictionary = {
		"ok": true,
		"depots": {},
		"drones": {},
		"sprinklers": {},
		"automation_structure_count": 0,
	}
	var seen: Dictionary = {}
	for structure_state in structure_states:
		if not structure_state is Dictionary:
			return {"ok": false}
		var raw_building_id: Variant = structure_state.get("building_id", null)
		var raw_structure_id: Variant = structure_state.get("structure_id", null)
		if (
			typeof(raw_building_id) != TYPE_STRING
			or typeof(raw_structure_id) != TYPE_STRING
			or seen.has(raw_structure_id)
		):
			return {"ok": false}
		var building: BuildingDefinition = building_catalog.get_definition(
			StringName(raw_building_id)
		)
		if building == null:
			return {"ok": false}
		var kind: StringName = AutomationContract.get_device_kind(building)
		if kind == &"":
			continue
		manifest["automation_structure_count"] += 1
		seen[raw_structure_id] = true
		match kind:
			AutomationContract.KIND_DEPOT:
				manifest["depots"][raw_structure_id] = {
					"building": building, "state": structure_state
				}
			AutomationContract.KIND_SPRINKLER:
				manifest["sprinklers"][raw_structure_id] = {
					"building": building, "state": structure_state
				}
			_:
				manifest["drones"][raw_structure_id] = {
					"building": building, "state": structure_state
				}
	return manifest


func _depot_state_is_valid(state: Dictionary, depot_id: StringName) -> bool:
	return (
		state.size() == 3
		and RuntimeValueValidator.is_integer(state.get("schema_version", null))
		and int(state["schema_version"]) == AutomationStorage.AUTOMATION_STORAGE_STATE_VERSION
		and typeof(state.get("structure_id", null)) == TYPE_STRING
		and StringName(state["structure_id"]) == depot_id
		and _saved_inventory_is_valid(
			state.get("inventory", null), StringName("%s.storage" % str(depot_id)), 24
		)
	)


func _job_state_is_valid(
	job: Dictionary, manifest: Dictionary, saved_depots: Dictionary, task_owner_id: StringName
) -> bool:
	var raw_structure_id: Variant = job.get("structure_id", null)
	var raw_owner_id: Variant = job.get("owner_id", null)
	var raw_source_id: Variant = job.get("source_id", null)
	var raw_destination_id: Variant = job.get("destination_id", null)
	var raw_filter: Variant = job.get("filter_item_id", null)
	var raw_enabled: Variant = job.get("enabled", null)
	var raw_priority: Variant = job.get("priority", null)
	var raw_interval: Variant = job.get("interval_seconds", null)
	var raw_phase: Variant = job.get("phase", null)
	var raw_interval_elapsed: Variant = job.get("interval_elapsed_seconds", null)
	var raw_progress: Variant = job.get("progress_seconds", null)
	var raw_duration: Variant = job.get("trip_duration_seconds", null)
	var raw_status: Variant = job.get("status", null)
	var raw_last_transfer: Variant = job.get("last_transfer_quantity", null)
	var raw_cargo: Variant = job.get("cargo", null)
	if (
		typeof(raw_structure_id) != TYPE_STRING
		or typeof(raw_owner_id) != TYPE_STRING
		or StringName(raw_owner_id) != task_owner_id
		or typeof(raw_source_id) != TYPE_STRING
		or str(raw_source_id).is_empty()
		or typeof(raw_destination_id) != TYPE_STRING
		or not saved_depots.has(raw_destination_id)
		or (typeof(raw_filter) != TYPE_STRING and typeof(raw_filter) != TYPE_STRING_NAME)
		or typeof(raw_enabled) != TYPE_BOOL
		or not RuntimeValueValidator.is_integer(raw_priority)
		or int(raw_priority) < 0
		or int(raw_priority) > AutomationContract.MAX_PRIORITY
		or not RuntimeValueValidator.is_number(raw_interval)
		or float(raw_interval) < AutomationContract.MIN_TASK_INTERVAL_SECONDS
		or float(raw_interval) > AutomationContract.MAX_TASK_INTERVAL_SECONDS
		or typeof(raw_phase) != TYPE_STRING
		or (
			StringName(raw_phase)
			not in [
				AutomationContract.PHASE_WAITING,
				AutomationContract.PHASE_TO_SOURCE,
				AutomationContract.PHASE_TO_DESTINATION,
			]
		)
		or not RuntimeValueValidator.is_number(raw_interval_elapsed)
		or float(raw_interval_elapsed) < 0.0
		or float(raw_interval_elapsed) > float(raw_interval)
		or not RuntimeValueValidator.is_number(raw_progress)
		or float(raw_progress) < 0.0
		or not RuntimeValueValidator.is_number(raw_duration)
		or float(raw_duration) < 0.0
		or float(raw_duration) > 300.0
		or float(raw_progress) > float(raw_duration)
		or typeof(raw_status) != TYPE_STRING
		or not _job_status_is_valid(str(raw_status))
		or not RuntimeValueValidator.is_integer(raw_last_transfer)
		or int(raw_last_transfer) < 0
		or int(raw_last_transfer) > AutomationContract.MAX_DRONE_CARGO_UNITS
		or not raw_cargo is Dictionary
	):
		return false
	var device_entry: Dictionary = manifest["drones"][raw_structure_id]
	var device_definition: BuildingDefinition = device_entry["building"] as BuildingDefinition
	var kind: StringName = AutomationContract.get_device_kind(device_definition)
	var source: Node3D = _get_source_for_device_by_kind(kind, StringName(raw_source_id))
	if not is_instance_valid(source):
		return false
	var supported_items: Array[StringName] = _get_source_item_ids_by_kind(kind, source)
	var filter_id: StringName = StringName(str(raw_filter))
	if filter_id != &"" and not supported_items.has(filter_id):
		return false
	var destination_entry: Dictionary = manifest["depots"][raw_destination_id]
	var destination_position: Vector3 = _state_position(destination_entry["state"])
	var device_position: Vector3 = _state_position(device_entry["state"])
	if (
		device_position.distance_to(source.position) > device_definition.task_range_m
		or device_position.distance_to(destination_position) > device_definition.task_range_m
	):
		return false
	var cargo_owner_id: StringName = StringName("%s.cargo" % raw_structure_id)
	if not _saved_inventory_is_valid(
		raw_cargo, cargo_owner_id, AutomationContract.MAX_DRONE_CARGO_UNITS
	):
		return false
	var cargo_inventory: InventorySystem = _make_validation_inventory(
		cargo_owner_id, AutomationContract.MAX_DRONE_CARGO_UNITS
	)
	if not is_instance_valid(cargo_inventory):
		return false
	var restored_cargo: Dictionary = cargo_inventory.restore_state(raw_cargo, true)
	var cargo_total: int = _inventory_total(cargo_inventory)
	var cargo_matches_filter: bool = (
		filter_id == &"" or _inventory_contains_only(cargo_inventory, filter_id)
	)
	cargo_inventory.free()
	if (
		not bool(restored_cargo.get("ok", false))
		or cargo_total > AutomationContract.MAX_DRONE_CARGO_UNITS
		or not cargo_matches_filter
	):
		return false
	var phase: StringName = StringName(raw_phase)
	if phase == AutomationContract.PHASE_WAITING:
		return cargo_total == 0 and float(raw_progress) == 0.0 and float(raw_duration) == 0.0
	if float(raw_duration) <= 0.0:
		return false
	if phase == AutomationContract.PHASE_TO_SOURCE:
		return cargo_total == 0
	return cargo_total > 0


func _sprinkler_state_is_valid(state: Dictionary, task_owner_id: StringName) -> bool:
	var raw_id: Variant = state.get("structure_id", null)
	var raw_owner_id: Variant = state.get("owner_id", null)
	var raw_enabled: Variant = state.get("enabled", null)
	var raw_interval: Variant = state.get("interval_seconds", null)
	var raw_elapsed: Variant = state.get("elapsed_seconds", null)
	var raw_status: Variant = state.get("status", null)
	var raw_plot_id: Variant = state.get("target_plot_id", null)
	return (
		typeof(raw_id) == TYPE_STRING
		and typeof(raw_owner_id) == TYPE_STRING
		and StringName(raw_owner_id) == task_owner_id
		and typeof(raw_enabled) == TYPE_BOOL
		and RuntimeValueValidator.is_number(raw_interval)
		and float(raw_interval) >= AutomationContract.MIN_TASK_INTERVAL_SECONDS
		and float(raw_interval) <= AutomationContract.MAX_TASK_INTERVAL_SECONDS
		and RuntimeValueValidator.is_number(raw_elapsed)
		and float(raw_elapsed) >= 0.0
		and float(raw_elapsed) <= float(raw_interval)
		and typeof(raw_status) == TYPE_STRING
		and raw_status in _valid_sprinkler_statuses()
		and typeof(raw_plot_id) == TYPE_STRING
		and _sprinkler_target_id_is_valid(str(raw_plot_id))
	)


func _sprinkler_target_id_is_valid(plot_id: String) -> bool:
	if plot_id.is_empty():
		return true
	var prefix: String = "%s.farmplot." % str(island.definition.island_id)
	if not plot_id.begins_with(prefix):
		return false
	var ordinal_text: String = plot_id.trim_prefix(prefix)
	return ordinal_text.is_valid_int() and int(ordinal_text) >= 1


func _saved_inventory_is_valid(state: Variant, owner_id: StringName, slots: int) -> bool:
	if not state is Dictionary:
		return false
	var raw_capacity: Variant = state.get("slot_capacity", null)
	if not RuntimeValueValidator.is_integer(raw_capacity) or int(raw_capacity) != slots:
		return false
	var inventory: InventorySystem = _make_validation_inventory(owner_id, slots)
	if not is_instance_valid(inventory):
		return false
	var valid: bool = inventory.can_restore_state(state, true)
	inventory.free()
	return valid


func _make_validation_inventory(owner_id: StringName, slots: int) -> InventorySystem:
	var inventory: InventorySystem = INVENTORY_SCRIPT.new() as InventorySystem
	inventory.owner_id = owner_id
	inventory.starting_slots = slots
	for path in ITEM_PATHS:
		var definition: ItemDefinition = load(path) as ItemDefinition
		if definition == null or not inventory.register_definition(definition):
			inventory.free()
			return null
	return inventory


func _inventory_total(inventory: InventorySystem) -> int:
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total


func _inventory_contains_only(inventory: InventorySystem, item_id: StringName) -> bool:
	for slot in inventory.get_all_slots():
		if not slot.is_empty() and StringName(str(slot.get("item_id", ""))) != item_id:
			return false
	return true


func _get_source_for_device_by_kind(kind: StringName, source_id: StringName) -> Node3D:
	if kind == AutomationContract.KIND_TRANSPORT:
		for node in island.get_resource_nodes():
			if node.stable_id == source_id:
				return node
	elif kind == AutomationContract.KIND_FISHING:
		return fishing_runtime.get_spot(source_id)
	return null


func _get_source_item_ids_by_kind(kind: StringName, source: Node3D) -> Array[StringName]:
	var result: Array[StringName] = []
	if kind == AutomationContract.KIND_TRANSPORT:
		var node: HarvestableResourceNode = source as HarvestableResourceNode
		if is_instance_valid(node) and node.definition != null:
			result.append(node.definition.item_id)
	elif source is FishingSpot:
		var spot: FishingSpot = source as FishingSpot
		if spot.definition != null:
			result = spot.definition.get_item_ids()
	return result


func _state_position(state: Dictionary) -> Vector3:
	var raw_position: Variant = state.get("position", null)
	if not raw_position is Array or raw_position.size() != 3:
		return Vector3(INF, INF, INF)
	if (
		not RuntimeValueValidator.is_number(raw_position[0])
		or not RuntimeValueValidator.is_number(raw_position[1])
		or not RuntimeValueValidator.is_number(raw_position[2])
	):
		return Vector3(INF, INF, INF)
	return Vector3(float(raw_position[0]), float(raw_position[1]), float(raw_position[2]))


func _job_status_is_valid(status: String) -> bool:
	if status in _valid_job_statuses():
		return true
	for prefix in ["Returning with ", "Delivered "]:
		if status.begins_with(prefix):
			var quantity_text: String = status.trim_prefix(prefix)
			if not quantity_text.is_valid_int():
				return false
			var quantity: int = int(quantity_text)
			return (
				quantity_text == str(quantity)
				and quantity >= 1
				and quantity <= AutomationContract.MAX_DRONE_CARGO_UNITS
			)
	return false


func _valid_job_statuses() -> Array[String]:
	return [
		"Paused",
		"Scheduled",
		"Outbound",
		"Source empty",
		"Filter mismatch",
		"Cargo full",
		"Storage full",
		"Device unavailable",
		"Source unavailable",
		"Destination unavailable",
		"Out of range",
		"No power",
		"Cargo unavailable",
		"Route unavailable",
	]


func _valid_sprinkler_statuses() -> Array[String]:
	return [
		"Paused",
		"Scheduled",
		"No power",
		"No cistern",
		"Cistern out of range",
		"No water",
		"No dry plot in range",
		"Plot no longer needs water",
		"Watered",
	]
