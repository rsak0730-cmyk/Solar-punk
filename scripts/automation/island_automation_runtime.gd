class_name IslandAutomationRuntime
extends Node

signal automation_state_changed(state: Dictionary)

const SAVE_DIRTY_INTERVAL_SECONDS: float = 8.0
const SIMULATION_TICK_SECONDS: float = 1.0
const MAX_FRAME_SIMULATION_SECONDS: float = 5.0
const DRONE_TRAVEL_SPEED_MPS: float = 5.0
const SPRINKLER_INTERVAL_SECONDS: float = 8.0
const INVENTORY_SCRIPT: Script = preload("res://scripts/inventory/inventory_system.gd")
const ITEM_PATHS: Array[String] = AutomationStorage.STORAGE_ITEM_PATHS

var island: IslandScene
var _building_catalog: BuildingCatalog
var _energy_runtime: IslandEnergyRuntime
var _fishing_runtime: IslandFishingRuntime
var _persistence_validator: AutomationPersistenceValidator = AutomationPersistenceValidator.new()
var _state_presenter: AutomationStatePresenter = AutomationStatePresenter.new()
var _depot_storage: Dictionary = {}
var _cargo_inventories: Dictionary = {}
var _jobs: Dictionary = {}
var _sprinkler_states: Dictionary = {}
var _simulation_accumulator: float = 0.0
var _dirty_accumulator: float = 0.0
var _simulation_dirty: bool = false


func configure(
	island_owner: IslandScene,
	building_catalog: BuildingCatalog,
	energy_runtime: IslandEnergyRuntime,
	fishing_runtime: IslandFishingRuntime
) -> bool:
	if (
		island_owner == null
		or island_owner.definition == null
		or building_catalog == null
		or energy_runtime == null
		or fishing_runtime == null
	):
		return false
	island = island_owner
	_building_catalog = building_catalog
	_energy_runtime = energy_runtime
	_fishing_runtime = fishing_runtime
	if not _persistence_validator.configure(island, _building_catalog, _fishing_runtime):
		return false
	refresh_structures()
	return true


func refresh_structures() -> void:
	if not is_instance_valid(island) or not is_instance_valid(_building_catalog):
		return
	var expected_depots: Dictionary = {}
	var expected_drones: Dictionary = {}
	var expected_sprinklers: Dictionary = {}
	for structure in island.get_placed_structures():
		if structure.definition == null:
			continue
		match AutomationContract.get_device_kind(structure.definition):
			AutomationContract.KIND_DEPOT:
				expected_depots[structure.structure_id] = structure
				_ensure_depot_storage(structure)
			AutomationContract.KIND_TRANSPORT, AutomationContract.KIND_FISHING:
				expected_drones[structure.structure_id] = structure
				_ensure_cargo_inventory(structure.structure_id)
			AutomationContract.KIND_SPRINKLER:
				expected_sprinklers[structure.structure_id] = structure
				if not _sprinkler_states.has(structure.structure_id):
					_sprinkler_states[structure.structure_id] = _make_default_sprinkler_state(
						structure.structure_id
					)
	for structure_id in _depot_storage.keys():
		if not expected_depots.has(structure_id):
			var storage: AutomationStorage = _depot_storage[structure_id] as AutomationStorage
			if is_instance_valid(storage):
				storage.queue_free()
			_depot_storage.erase(structure_id)
	for structure_id in _cargo_inventories.keys():
		if not expected_drones.has(structure_id):
			var cargo: InventorySystem = _cargo_inventories[structure_id] as InventorySystem
			if is_instance_valid(cargo):
				cargo.queue_free()
			_cargo_inventories.erase(structure_id)
			_jobs.erase(structure_id)
	for structure_id in _sprinkler_states.keys():
		if not expected_sprinklers.has(structure_id):
			_sprinkler_states.erase(structure_id)
	_emit_state_changed()


func get_job(device_id: StringName) -> Dictionary:
	return (_jobs.get(device_id, {}) as Dictionary).duplicate(true)


func get_depot_storage(depot_id: StringName) -> AutomationStorage:
	return _depot_storage.get(depot_id) as AutomationStorage


func get_cargo_inventory(device_id: StringName) -> InventorySystem:
	return _cargo_inventories.get(device_id) as InventorySystem


func configure_job(
	device_id: StringName,
	source_id: StringName,
	destination_id: StringName,
	filter_item_id: StringName = &"",
	interval_seconds: float = 10.0,
	priority: int = 0
) -> Dictionary:
	var device: PlacedStructure = _get_drone(device_id)
	if not is_instance_valid(device):
		return _failure("Select a placed transport or fishing drone.")
	if (
		not is_finite(interval_seconds)
		or interval_seconds < AutomationContract.MIN_TASK_INTERVAL_SECONDS
		or interval_seconds > AutomationContract.MAX_TASK_INTERVAL_SECONDS
		or priority < 0
		or priority > AutomationContract.MAX_PRIORITY
	):
		return _failure("Task interval or priority is outside the allowed range.")
	var source: Node3D = _get_source_for_device(device, source_id)
	var destination: PlacedStructure = island.get_placed_structure(destination_id)
	var storage: AutomationStorage = get_depot_storage(destination_id)
	if not is_instance_valid(source):
		return _failure("Source is unavailable or does not match this drone.")
	if (
		not is_instance_valid(destination)
		or not is_instance_valid(storage)
		or not is_instance_valid(storage.inventory)
	):
		return _failure("Choose a placed Resource Depot as the destination.")
	var supported_items: Array[StringName] = _get_source_item_ids(device, source)
	if filter_item_id != &"" and not supported_items.has(filter_item_id):
		return _failure("The item filter is not produced by this source.")
	var task_range: float = device.definition.task_range_m
	if (
		device.position.distance_to(source.position) > task_range
		or device.position.distance_to(destination.position) > task_range
	):
		return _failure(
			"Source and destination must both be within %.0f m of the drone." % task_range
		)
	var cargo: InventorySystem = _ensure_cargo_inventory(device_id)
	if not is_instance_valid(cargo):
		return _failure("Drone cargo could not be initialized.")
	var existing: Dictionary = _jobs.get(device_id, {})
	var route_changed: bool = (
		str(existing.get("source_id", "")) != str(source_id)
		or str(existing.get("destination_id", "")) != str(destination_id)
		or str(existing.get("filter_item_id", "")) != str(filter_item_id)
	)
	if route_changed and _inventory_total(cargo) > 0:
		return _failure("Deliver or clear the drone cargo before changing its route or filter.")
	var enabled: bool = bool(existing.get("enabled", false))
	var owner_id: StringName = _get_task_owner_id()
	var phase: StringName = (
		AutomationContract.PHASE_WAITING
		if route_changed or existing.is_empty()
		else StringName(str(existing.get("phase", AutomationContract.PHASE_WAITING)))
	)
	var job: Dictionary = {
		"structure_id": str(device_id),
		"owner_id": str(owner_id),
		"source_id": str(source_id),
		"destination_id": str(destination_id),
		"filter_item_id": str(filter_item_id),
		"enabled": enabled,
		"priority": priority,
		"interval_seconds": interval_seconds,
		"phase": str(phase),
		"interval_elapsed_seconds":
		(
			0.0
			if route_changed
			else minf(float(existing.get("interval_elapsed_seconds", 0.0)), interval_seconds)
		),
		"progress_seconds": 0.0 if route_changed else float(existing.get("progress_seconds", 0.0)),
		"trip_duration_seconds":
		0.0 if route_changed else float(existing.get("trip_duration_seconds", 0.0)),
		"status": "Scheduled" if enabled else "Paused",
		"last_transfer_quantity": int(existing.get("last_transfer_quantity", 0)),
	}
	_jobs[device_id] = job
	_mark_state_changed()
	return {"ok": true, "structure_id": device_id, "job": job.duplicate(true)}


func set_device_enabled(device_id: StringName, enabled: bool) -> Dictionary:
	var device: PlacedStructure = (
		island.get_placed_structure(device_id) if is_instance_valid(island) else null
	)
	if not is_instance_valid(device) or device.definition == null:
		return _failure("Automation device was not found.")
	var kind: StringName = AutomationContract.get_device_kind(device.definition)
	if AutomationContract.is_drone_kind(kind):
		if not _jobs.has(device_id):
			return _failure("Configure a source and depot route before starting this drone.")
		var job: Dictionary = _jobs[device_id]
		job["enabled"] = enabled
		job["status"] = "Scheduled" if enabled else "Paused"
		_jobs[device_id] = job
		if not enabled:
			device.set_automation_state({"active": false, "in_flight": _is_job_in_flight(job)})
	elif kind == AutomationContract.KIND_SPRINKLER:
		var sprinkler: Dictionary = _sprinkler_states.get(
			device_id, _make_default_sprinkler_state(device_id)
		)
		sprinkler["enabled"] = enabled
		sprinkler["status"] = "Scheduled" if enabled else "Paused"
		_sprinkler_states[device_id] = sprinkler
	else:
		return _failure("This structure has no automation task to enable.")
	_mark_state_changed()
	return {"ok": true, "structure_id": device_id, "enabled": enabled}


func clear_job(device_id: StringName) -> Dictionary:
	if not _jobs.has(device_id):
		return _failure("This drone has no configured task.")
	var cargo: InventorySystem = get_cargo_inventory(device_id)
	if is_instance_valid(cargo) and _inventory_total(cargo) > 0:
		return _failure("Deliver or recover the drone cargo before clearing its task.")
	var device: PlacedStructure = _get_drone(device_id)
	if is_instance_valid(device):
		device.set_automation_state({"active": false, "in_flight": false})
	_jobs.erase(device_id)
	_mark_state_changed()
	return {"ok": true, "structure_id": device_id}


func transfer_player_items_to_depot(depot_id: StringName) -> Dictionary:
	var depot: PlacedStructure = (
		island.get_placed_structure(depot_id) if is_instance_valid(island) else null
	)
	var storage: AutomationStorage = get_depot_storage(depot_id)
	var player_inventory: InventorySystem = _get_player_inventory()
	if not _is_player_near_depot(depot):
		return _failure("Move within 4.5 m of the Resource Depot to store items.")
	if not is_instance_valid(storage) or not is_instance_valid(player_inventory):
		return _failure("Player inventory or depot storage is unavailable.")
	var transferred: int = 0
	for slot_index in range(player_inventory.get_slot_count()):
		if player_inventory.get_slot(slot_index).is_empty():
			continue
		var result: Dictionary = player_inventory.transfer_to(storage.inventory, slot_index)
		transferred += int(result.get("transferred", 0))
	if transferred <= 0:
		return _failure("No items could be stored; the depot may be full.")
	_mark_state_changed()
	return {"ok": true, "transferred": transferred, "depot_id": depot_id}


func transfer_depot_items_to_player(depot_id: StringName) -> Dictionary:
	var depot: PlacedStructure = (
		island.get_placed_structure(depot_id) if is_instance_valid(island) else null
	)
	var storage: AutomationStorage = get_depot_storage(depot_id)
	var player_inventory: InventorySystem = _get_player_inventory()
	if not _is_player_near_depot(depot):
		return _failure("Move within 4.5 m of the Resource Depot to take items.")
	if not is_instance_valid(storage) or not is_instance_valid(player_inventory):
		return _failure("Player inventory or depot storage is unavailable.")
	var transferred: int = 0
	for slot_index in range(storage.inventory.get_slot_count()):
		if storage.inventory.get_slot(slot_index).is_empty():
			continue
		var result: Dictionary = storage.inventory.transfer_to(player_inventory, slot_index)
		transferred += int(result.get("transferred", 0))
	if transferred <= 0:
		return _failure("No depot items could be moved; check pack capacity.")
	_mark_state_changed()
	return {"ok": true, "transferred": transferred, "depot_id": depot_id}


func can_remove_structure(structure_id: StringName) -> Dictionary:
	var structure: PlacedStructure = (
		island.get_placed_structure(structure_id) if is_instance_valid(island) else null
	)
	if not is_instance_valid(structure) or structure.definition == null:
		return {"ok": true}
	var kind: StringName = AutomationContract.get_device_kind(structure.definition)
	if kind == AutomationContract.KIND_DEPOT:
		var storage: AutomationStorage = get_depot_storage(structure_id)
		if is_instance_valid(storage) and storage.get_item_total() > 0:
			return _failure("Empty the Resource Depot before dismantling it.")
		for job in _jobs.values():
			if StringName(str(job.get("destination_id", ""))) == structure_id:
				return _failure("Clear every drone route to this depot before dismantling it.")
	if AutomationContract.is_drone_kind(kind):
		var cargo: InventorySystem = get_cargo_inventory(structure_id)
		if is_instance_valid(cargo) and _inventory_total(cargo) > 0:
			return _failure("Recover the drone cargo before dismantling it.")
		if _jobs.has(structure_id):
			return _failure("Clear this drone task before dismantling it.")
	return {"ok": true}


func simulate(delta_seconds: float) -> void:
	if not is_finite(delta_seconds) or delta_seconds <= 0.0 or not is_instance_valid(island):
		return
	var bounded_delta: float = minf(delta_seconds, MAX_FRAME_SIMULATION_SECONDS)
	_simulation_accumulator += bounded_delta
	_dirty_accumulator += bounded_delta
	while _simulation_accumulator >= SIMULATION_TICK_SECONDS:
		_simulation_accumulator -= SIMULATION_TICK_SECONDS
		_simulation_dirty = _run_sprinkler_steps(SIMULATION_TICK_SECONDS) or _simulation_dirty
		_simulation_dirty = _run_job_steps(SIMULATION_TICK_SECONDS) or _simulation_dirty
	if _simulation_dirty and _dirty_accumulator >= SAVE_DIRTY_INTERVAL_SECONDS:
		_simulation_dirty = false
		_dirty_accumulator = 0.0
		_mark_state_changed()


func serialize_state() -> Dictionary:
	var depots: Array[Dictionary] = []
	var depot_ids: Array[String] = []
	for depot_id in _depot_storage.keys():
		depot_ids.append(str(depot_id))
	depot_ids.sort()
	for depot_id in depot_ids:
		var storage: AutomationStorage = _depot_storage[StringName(depot_id)] as AutomationStorage
		if is_instance_valid(storage):
			depots.append(storage.serialize_state())
	var jobs: Array[Dictionary] = []
	var job_ids: Array[String] = []
	for device_id in _jobs.keys():
		job_ids.append(str(device_id))
	job_ids.sort()
	for device_id in job_ids:
		var job: Dictionary = (_jobs[StringName(device_id)] as Dictionary).duplicate(true)
		var cargo: InventorySystem = get_cargo_inventory(StringName(device_id))
		job["cargo"] = cargo.serialize_state() if is_instance_valid(cargo) else {}
		jobs.append(job)
	var sprinklers: Array[Dictionary] = []
	var sprinkler_ids: Array[String] = []
	for device_id in _sprinkler_states.keys():
		sprinkler_ids.append(str(device_id))
	sprinkler_ids.sort()
	for device_id in sprinkler_ids:
		sprinklers.append(_sprinkler_states[StringName(device_id)].duplicate(true))
	return {
		"schema_version": AutomationContract.AUTOMATION_SCHEMA_VERSION,
		"depots": depots,
		"jobs": jobs,
		"sprinklers": sprinklers,
	}


func can_restore_state(state: Variant, structure_states: Variant) -> bool:
	return _persistence_validator.can_restore_state(state, structure_states, _get_task_owner_id())


func restore_state(state: Variant) -> bool:
	if not can_restore_state(state, _serialize_structure_states()):
		return false
	refresh_structures()
	if state is Dictionary and state.is_empty():
		reset_runtime_state()
		return true
	for depot_state in state["depots"]:
		var storage: AutomationStorage = get_depot_storage(StringName(depot_state["structure_id"]))
		if not is_instance_valid(storage) or not storage.restore_state(depot_state):
			return false
	for job_state in state["jobs"]:
		var device_id: StringName = StringName(job_state["structure_id"])
		var cargo: InventorySystem = get_cargo_inventory(device_id)
		if (
			not is_instance_valid(cargo)
			or not bool(cargo.restore_state(job_state["cargo"], true).get("ok", false))
		):
			return false
		var job: Dictionary = job_state.duplicate(true)
		job.erase("cargo")
		_jobs[device_id] = job
		var device: PlacedStructure = _get_drone(device_id)
		var route: Dictionary = _resolve_route(device, job)
		if bool(route.get("ok", false)):
			_update_drone_visual(
				device,
				job,
				route["source"] as Node3D,
				route["destination"] as PlacedStructure,
				bool(job.get("enabled", false)) and _is_powered(device_id)
			)
	for sprinkler_state in state["sprinklers"]:
		var device_id: StringName = StringName(sprinkler_state["structure_id"])
		_sprinkler_states[device_id] = sprinkler_state.duplicate(true)
	_simulation_accumulator = 0.0
	_dirty_accumulator = 0.0
	_simulation_dirty = false
	_emit_state_changed()
	return true


func reset_runtime_state() -> void:
	_jobs.clear()
	for cargo in _cargo_inventories.values():
		if is_instance_valid(cargo):
			(cargo as InventorySystem).reset_to_defaults()
	for storage in _depot_storage.values():
		if is_instance_valid(storage):
			(storage as AutomationStorage).reset_to_defaults()
	_sprinkler_states.clear()
	_simulation_accumulator = 0.0
	_dirty_accumulator = 0.0
	_simulation_dirty = false
	refresh_structures()


func get_current_state() -> Dictionary:
	return _state_presenter.build_current_state(
		island,
		_fishing_runtime,
		_jobs,
		_sprinkler_states,
		_depot_storage,
		_cargo_inventories,
		Callable(self, "_is_powered")
	)


func _run_job_steps(delta: float) -> bool:
	var device_ids: Array[String] = []
	for device_id in _jobs.keys():
		device_ids.append(str(device_id))
	device_ids.sort_custom(
		func(first_id: String, second_id: String) -> bool:
			var first_job: Dictionary = _jobs[StringName(first_id)]
			var second_job: Dictionary = _jobs[StringName(second_id)]
			var first_priority: int = int(first_job.get("priority", 0))
			var second_priority: int = int(second_job.get("priority", 0))
			return (
				first_priority > second_priority
				if first_priority != second_priority
				else first_id < second_id
			)
	)
	var changed: bool = false
	for raw_device_id in device_ids:
		changed = _run_job_step(StringName(raw_device_id), delta) or changed
	return changed


func _run_job_step(device_id: StringName, delta: float) -> bool:
	var job: Dictionary = _jobs.get(device_id, {})
	if job.is_empty():
		return false
	var device: PlacedStructure = _get_drone(device_id)
	if not is_instance_valid(device):
		return _set_job_status(job, "Device unavailable")
	if not bool(job.get("enabled", false)):
		device.set_automation_state({"active": false, "in_flight": _is_job_in_flight(job)})
		return _set_job_status(job, "Paused")
	var route: Dictionary = _resolve_route(device, job)
	if not bool(route.get("ok", false)):
		device.set_automation_state({"active": false, "in_flight": _is_job_in_flight(job)})
		return _set_job_status(job, str(route.get("status", "Route unavailable")))
	var powered: bool = _is_powered(device_id)
	if not powered:
		device.set_automation_state({"active": false, "in_flight": _is_job_in_flight(job)})
		return _set_job_status(job, "No power")
	var source: Node3D = route["source"] as Node3D
	var destination: PlacedStructure = route["destination"] as PlacedStructure
	var phase: StringName = StringName(str(job.get("phase", AutomationContract.PHASE_WAITING)))
	if phase == AutomationContract.PHASE_WAITING:
		var elapsed: float = float(job.get("interval_elapsed_seconds", 0.0)) + delta
		job["interval_elapsed_seconds"] = elapsed
		if elapsed >= float(job.get("interval_seconds", 10.0)):
			job["interval_elapsed_seconds"] = 0.0
			job["phase"] = str(AutomationContract.PHASE_TO_SOURCE)
			job["progress_seconds"] = 0.0
			job["trip_duration_seconds"] = _travel_duration(device.position, source.position)
			job["status"] = "Outbound"
			_jobs[device_id] = job
			_update_drone_visual(device, job, source, destination, true)
			_simulation_dirty = true
			return true
		job["status"] = "Scheduled"
		_jobs[device_id] = job
		device.set_automation_state({"active": false, "in_flight": false})
		_simulation_dirty = true
		return true
	if phase == AutomationContract.PHASE_TO_SOURCE:
		job["progress_seconds"] = minf(
			float(job.get("progress_seconds", 0.0)) + delta,
			float(job.get("trip_duration_seconds", 0.0))
		)
		if float(job["progress_seconds"]) + 0.0001 >= float(job["trip_duration_seconds"]):
			var arrival: Dictionary = _collect_from_source(device, source, job)
			if not bool(arrival.get("ok", false)):
				job["phase"] = str(AutomationContract.PHASE_WAITING)
				job["progress_seconds"] = 0.0
				job["trip_duration_seconds"] = 0.0
				job["interval_elapsed_seconds"] = 0.0
				job["status"] = str(arrival.get("status", "Source unavailable"))
				_jobs[device_id] = job
				device.set_automation_state({"active": false, "in_flight": false})
				_mark_state_changed()
				return true
			job["phase"] = str(AutomationContract.PHASE_TO_DESTINATION)
			job["progress_seconds"] = 0.0
			job["trip_duration_seconds"] = _travel_duration(source.position, destination.position)
			job["status"] = "Returning with %d" % int(arrival.get("loaded", 0))
			_jobs[device_id] = job
			_update_drone_visual(device, job, source, destination, true)
			_mark_state_changed()
			return true
		_jobs[device_id] = job
		_update_drone_visual(device, job, source, destination, true)
		_simulation_dirty = true
		return true
	if phase == AutomationContract.PHASE_TO_DESTINATION:
		job["progress_seconds"] = minf(
			float(job.get("progress_seconds", 0.0)) + delta,
			float(job.get("trip_duration_seconds", 0.0))
		)
		if float(job["progress_seconds"]) + 0.0001 >= float(job["trip_duration_seconds"]):
			var delivery: Dictionary = _deliver_to_destination(device_id, destination)
			job["last_transfer_quantity"] = int(delivery.get("transferred", 0))
			if bool(delivery.get("complete", false)):
				job["phase"] = str(AutomationContract.PHASE_WAITING)
				job["progress_seconds"] = 0.0
				job["trip_duration_seconds"] = 0.0
				job["interval_elapsed_seconds"] = 0.0
				job["status"] = "Delivered %d" % int(delivery.get("transferred", 0))
			else:
				job["progress_seconds"] = float(job.get("trip_duration_seconds", 0.0))
				job["status"] = str(delivery.get("status", "Storage full"))
			_jobs[device_id] = job
			if bool(delivery.get("changed", false)):
				_mark_state_changed()
			else:
				_simulation_dirty = true
			_update_drone_visual(device, job, source, destination, true)
			return true
		_jobs[device_id] = job
		_update_drone_visual(device, job, source, destination, true)
		_simulation_dirty = true
		return true
	return _set_job_status(job, "Route unavailable")


func _collect_from_source(device: PlacedStructure, source: Node3D, job: Dictionary) -> Dictionary:
	var cargo: InventorySystem = get_cargo_inventory(device.structure_id)
	if not is_instance_valid(cargo):
		return {"ok": false, "status": "Cargo unavailable"}
	var filter_id: StringName = StringName(str(job.get("filter_item_id", "")))
	var loaded: int = 0
	var failure_status: String = "Source empty"
	if AutomationContract.get_device_kind(device.definition) == AutomationContract.KIND_TRANSPORT:
		var node: HarvestableResourceNode = source as HarvestableResourceNode
		if not is_instance_valid(node) or node.definition == null:
			return {"ok": false, "status": "Source unavailable"}
		while _inventory_total(cargo) < AutomationContract.MAX_DRONE_CARGO_UNITS:
			var remaining_capacity: int = (
				AutomationContract.MAX_DRONE_CARGO_UNITS - _inventory_total(cargo)
			)
			var extracted: Dictionary = node.extract_to_inventory(
				cargo, filter_id, remaining_capacity, false
			)
			if not bool(extracted.get("ok", false)):
				failure_status = _job_status_for_source_error(
					str(extracted.get("status", "source_empty"))
				)
				break
			loaded += int(extracted.get("quantity", 0))
			if node.remaining_uses <= 0:
				break
	else:
		var spot: FishingSpot = source as FishingSpot
		if not is_instance_valid(spot):
			return {"ok": false, "status": "Source unavailable"}
		var remaining_capacity: int = (
			AutomationContract.MAX_DRONE_CARGO_UNITS - _inventory_total(cargo)
		)
		var catch_result: Dictionary = spot.collect_catch(
			cargo, filter_id, remaining_capacity, false
		)
		if bool(catch_result.get("ok", false)):
			loaded = int(catch_result.get("quantity", 0))
		else:
			failure_status = _job_status_for_source_error(
				str(catch_result.get("status", "source_empty"))
			)
	if loaded <= 0:
		return {"ok": false, "status": failure_status}
	return {"ok": true, "loaded": loaded}


func _deliver_to_destination(device_id: StringName, destination: PlacedStructure) -> Dictionary:
	var cargo: InventorySystem = get_cargo_inventory(device_id)
	var storage: AutomationStorage = get_depot_storage(destination.structure_id)
	if not is_instance_valid(cargo) or not is_instance_valid(storage):
		return {"complete": false, "status": "Destination unavailable"}
	var transferred_total: int = 0
	var capacity_blocked: bool = false
	for slot_index in range(cargo.get_slot_count()):
		if cargo.get_slot(slot_index).is_empty():
			continue
		var result: Dictionary = cargo.transfer_to(storage.inventory, slot_index)
		transferred_total += int(result.get("transferred", 0))
		if not bool(result.get("ok", false)) or not bool(result.get("complete", false)):
			capacity_blocked = true
			break
	var complete: bool = _inventory_total(cargo) == 0
	return {
		"complete": complete,
		"transferred": transferred_total,
		"changed": transferred_total > 0,
		"status": "Storage full" if capacity_blocked or not complete else "Delivered",
	}


func _run_sprinkler_steps(delta: float) -> bool:
	var changed: bool = false
	for structure in island.get_placed_structures():
		if (
			structure.definition == null
			or (
				AutomationContract.get_device_kind(structure.definition)
				!= AutomationContract.KIND_SPRINKLER
			)
		):
			continue
		var state: Dictionary = _sprinkler_states.get(
			structure.structure_id, _make_default_sprinkler_state(structure.structure_id)
		)
		if not bool(state.get("enabled", true)):
			changed = _set_sprinkler_status(state, "Paused") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		if not _is_powered(structure.structure_id):
			changed = _set_sprinkler_status(state, "No power") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		var cistern: RaincatchCistern = island.get_farm_runtime().get_raincatch_cistern()
		if not is_instance_valid(cistern):
			changed = _set_sprinkler_status(state, "No cistern") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		if structure.position.distance_to(cistern.position) > structure.definition.task_range_m:
			changed = _set_sprinkler_status(state, "Cistern out of range") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		var elapsed: float = float(state.get("elapsed_seconds", 0.0)) + delta
		var interval: float = float(state.get("interval_seconds", SPRINKLER_INTERVAL_SECONDS))
		if elapsed < interval:
			state["elapsed_seconds"] = elapsed
			state["status"] = "Scheduled"
			_sprinkler_states[structure.structure_id] = state
			_simulation_dirty = true
			continue
		state["elapsed_seconds"] = maxf(0.0, elapsed - interval)
		if cistern.get_available_water_units() <= 0:
			changed = _set_sprinkler_status(state, "No water") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		var target: FarmPlot = _nearest_dry_plot(structure)
		if not is_instance_valid(target):
			changed = _set_sprinkler_status(state, "No dry plot in range") or changed
			state["target_plot_id"] = ""
			_sprinkler_states[structure.structure_id] = state
			continue
		var consumed: Dictionary = cistern.consume_automated_water(false)
		if not bool(consumed.get("ok", false)):
			changed = _set_sprinkler_status(state, "No water") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		var watered: Dictionary = target.apply_water(false)
		if not bool(watered.get("ok", false)):
			cistern.water_units = mini(cistern.capacity, cistern.water_units + 1)
			changed = _set_sprinkler_status(state, "Plot no longer needs water") or changed
			_sprinkler_states[structure.structure_id] = state
			continue
		state["target_plot_id"] = str(target.plot_id)
		state["status"] = "Watered"
		_sprinkler_states[structure.structure_id] = state
		island.mark_runtime_state_changed()
		_emit_state_changed()
		changed = true
	return changed


func _nearest_dry_plot(sprinkler: PlacedStructure) -> FarmPlot:
	var candidates: Array[FarmPlot] = []
	for plot in island.get_farm_runtime().get_farm_plots():
		if plot.crop_id == &"" or not plot.can_water():
			continue
		if sprinkler.position.distance_to(plot.position) <= sprinkler.definition.task_range_m:
			candidates.append(plot)
	candidates.sort_custom(
		func(first: FarmPlot, second: FarmPlot) -> bool:
			var first_distance: float = sprinkler.position.distance_squared_to(first.position)
			var second_distance: float = sprinkler.position.distance_squared_to(second.position)
			if not is_equal_approx(first_distance, second_distance):
				return first_distance < second_distance
			return str(first.plot_id) < str(second.plot_id)
	)
	return candidates[0] if not candidates.is_empty() else null


func _resolve_route(device: PlacedStructure, job: Dictionary) -> Dictionary:
	var source_id: StringName = StringName(str(job.get("source_id", "")))
	var destination_id: StringName = StringName(str(job.get("destination_id", "")))
	var source: Node3D = _get_source_for_device(device, source_id)
	var destination: PlacedStructure = island.get_placed_structure(destination_id)
	var storage: AutomationStorage = get_depot_storage(destination_id)
	if not is_instance_valid(source):
		return {"ok": false, "status": "Source unavailable"}
	if (
		not is_instance_valid(destination)
		or not is_instance_valid(storage)
		or not is_instance_valid(storage.inventory)
	):
		return {"ok": false, "status": "Destination unavailable"}
	if (
		device.position.distance_to(source.position) > device.definition.task_range_m
		or device.position.distance_to(destination.position) > device.definition.task_range_m
	):
		return {"ok": false, "status": "Out of range"}
	return {"ok": true, "source": source, "destination": destination, "storage": storage}


func _get_source_for_device(device: PlacedStructure, source_id: StringName) -> Node3D:
	if not is_instance_valid(device) or device.definition == null or str(source_id).is_empty():
		return null
	var kind: StringName = AutomationContract.get_device_kind(device.definition)
	if kind == AutomationContract.KIND_TRANSPORT:
		for node in island.get_resource_nodes():
			if node.stable_id == source_id:
				return node
	elif kind == AutomationContract.KIND_FISHING and is_instance_valid(_fishing_runtime):
		var spot: FishingSpot = _fishing_runtime.get_spot(source_id)
		return spot if is_instance_valid(spot) else null
	return null


func _get_source_item_ids(device: PlacedStructure, source: Node3D) -> Array[StringName]:
	var result: Array[StringName] = []
	if AutomationContract.get_device_kind(device.definition) == AutomationContract.KIND_TRANSPORT:
		var node: HarvestableResourceNode = source as HarvestableResourceNode
		if is_instance_valid(node) and node.definition != null:
			result.append(node.definition.item_id)
	elif source is FishingSpot:
		var fishing_spot: FishingSpot = source as FishingSpot
		if fishing_spot.definition != null:
			result = fishing_spot.definition.get_item_ids()
	return result


func _get_drone(device_id: StringName) -> PlacedStructure:
	var structure: PlacedStructure = (
		island.get_placed_structure(device_id) if is_instance_valid(island) else null
	)
	if (
		is_instance_valid(structure)
		and structure.definition != null
		and AutomationContract.is_drone_kind(
			AutomationContract.get_device_kind(structure.definition)
		)
	):
		return structure
	return null


func _ensure_depot_storage(structure: PlacedStructure) -> AutomationStorage:
	var existing: AutomationStorage = (
		_depot_storage.get(structure.structure_id) as AutomationStorage
	)
	if is_instance_valid(existing):
		return existing
	var storage := AutomationStorage.new()
	storage.name = "AutomationStorage"
	if not storage.configure(structure.structure_id):
		return null
	structure.add_child(storage)
	_depot_storage[structure.structure_id] = storage
	return storage


func _ensure_cargo_inventory(device_id: StringName) -> InventorySystem:
	var existing: InventorySystem = _cargo_inventories.get(device_id) as InventorySystem
	if is_instance_valid(existing):
		return existing
	var cargo: InventorySystem = INVENTORY_SCRIPT.new() as InventorySystem
	cargo.name = "DroneCargo_%s" % _short_id(device_id)
	cargo.owner_id = StringName("%s.cargo" % str(device_id))
	cargo.starting_slots = AutomationContract.MAX_DRONE_CARGO_UNITS
	cargo.definition_paths = PackedStringArray(ITEM_PATHS)
	add_child(cargo)
	_cargo_inventories[device_id] = cargo
	return cargo


func _make_default_sprinkler_state(device_id: StringName) -> Dictionary:
	return {
		"structure_id": str(device_id),
		"owner_id": str(_get_task_owner_id()),
		"enabled": true,
		"interval_seconds": SPRINKLER_INTERVAL_SECONDS,
		"elapsed_seconds": 0.0,
		"status": "Scheduled",
		"target_plot_id": "",
	}


func _serialize_structure_states() -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	if not is_instance_valid(island):
		return states
	for structure in island.get_placed_structures():
		states.append(structure.serialize_state())
	return states


func _job_status_for_source_error(error_status: String) -> String:
	match error_status:
		"source_empty":
			return "Source empty"
		"filter_mismatch":
			return "Filter mismatch"
		"cargo_full", "inventory_full":
			return "Cargo full"
		_:
			return "Source unavailable"


func _set_job_status(job: Dictionary, status: String) -> bool:
	if str(job.get("status", "")) == status:
		return false
	job["status"] = status
	var device_id: StringName = StringName(str(job.get("structure_id", "")))
	_jobs[device_id] = job
	_simulation_dirty = true
	return true


func _set_sprinkler_status(state: Dictionary, status: String) -> bool:
	if str(state.get("status", "")) == status:
		return false
	state["status"] = status
	_simulation_dirty = true
	return true


func _update_drone_visual(
	device: PlacedStructure,
	job: Dictionary,
	source: Node3D,
	destination: PlacedStructure,
	powered: bool
) -> void:
	var phase: StringName = StringName(str(job.get("phase", "")))
	if phase == AutomationContract.PHASE_WAITING:
		device.set_automation_state({"active": false, "in_flight": false})
		return
	var start: Vector3 = device.position
	var finish: Vector3 = source.position
	if phase == AutomationContract.PHASE_TO_DESTINATION:
		start = source.position
		finish = destination.position
	var duration: float = maxf(0.001, float(job.get("trip_duration_seconds", 0.0)))
	var fraction: float = clampf(float(job.get("progress_seconds", 0.0)) / duration, 0.0, 1.0)
	var local_position: Vector3 = start.lerp(finish, fraction) + Vector3.UP * 1.45
	device.set_automation_flight_position(island.to_global(local_position), powered)


func _travel_duration(start: Vector3, finish: Vector3) -> float:
	return maxf(1.0, start.distance_to(finish) / DRONE_TRAVEL_SPEED_MPS)


func _is_job_in_flight(job: Dictionary) -> bool:
	return (
		StringName(str(job.get("phase", "")))
		in [
			AutomationContract.PHASE_TO_SOURCE,
			AutomationContract.PHASE_TO_DESTINATION,
		]
	)


func _is_powered(device_id: StringName) -> bool:
	return is_instance_valid(_energy_runtime) and _energy_runtime.is_structure_powered(device_id)


func _inventory_total(inventory: InventorySystem) -> int:
	if not is_instance_valid(inventory):
		return 0
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total


func _get_player_inventory() -> InventorySystem:
	if not is_instance_valid(island):
		return null
	var player: Node = island.get_tree().get_first_node_in_group("player_character")
	return player.get_node_or_null("Inventory") as InventorySystem if player != null else null


func _get_task_owner_id() -> StringName:
	var inventory: InventorySystem = _get_player_inventory()
	return (
		inventory.owner_id if is_instance_valid(inventory) else AutomationContract.DEFAULT_OWNER_ID
	)


func _is_player_near_depot(depot: PlacedStructure) -> bool:
	if not is_instance_valid(depot) or not is_instance_valid(island):
		return false
	var player: Node3D = island.get_tree().get_first_node_in_group("player_character") as Node3D
	return (
		is_instance_valid(player)
		and player.global_position.distance_to(depot.global_position) <= 4.5
	)


func _short_id(value: StringName) -> String:
	var text: String = str(value)
	var last_part: String = text.get_slice(".", text.get_slice_count(".") - 1)
	return last_part if not last_part.is_empty() else text


func _mark_state_changed() -> void:
	_simulation_dirty = false
	_dirty_accumulator = 0.0
	if is_instance_valid(island):
		island.mark_runtime_state_changed()
	_emit_state_changed()


func _emit_state_changed() -> void:
	automation_state_changed.emit(get_current_state())


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
