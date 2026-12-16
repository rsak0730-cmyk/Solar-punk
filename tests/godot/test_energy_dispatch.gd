extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const ENERGY_EPSILON: float = 0.00002
const WORKBENCH_ID: StringName = EnergyContract.SMART_WORKBENCH_BUILDING_ID
const BATTERY_ID: StringName = EnergyContract.BATTERY_BUILDING_ID

var _failures: int = 0
var _root_node: Node3D
var _world_manager: WorldManager
var _island: IslandScene
var _runtime: IslandEnergyRuntime
var _first_workbench_id: StringName = &""
var _second_workbench_id: StringName = &""
var _battery_id: StringName = &""


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	await _setup_world()
	if not is_instance_valid(_runtime):
		push_error("Energy dispatch test world did not initialize.")
		quit(1)
		return
	_create_shared_network()
	_test_multi_consumer_allocation_and_battery_conservation()
	_root_node.queue_free()
	if _failures == 0:
		print("Energy dispatch tests passed.")
	quit(_failures)


func _setup_world() -> void:
	_root_node = Node3D.new()
	_root_node.name = "EnergyDispatchTestRoot"
	root.add_child(_root_node)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_root_node.add_child(_world_manager)
	for _frame in range(8):
		await process_frame
		await physics_frame
	_island = _world_manager.get_active_island()
	if _island != null:
		_runtime = _island.get_energy_runtime()


func _create_shared_network() -> void:
	var catalog := BuildingCatalog.new()
	_check(
		catalog.load_default_definitions(), "renewable building definitions load for dispatch tests"
	)
	var workbench: BuildingDefinition = catalog.get_definition(WORKBENCH_ID)
	var battery: BuildingDefinition = catalog.get_definition(BATTERY_ID)
	_first_workbench_id = _place_structure(workbench, Vector2(0.0, 4.0))
	_second_workbench_id = _place_structure(workbench, Vector2(10.0, 4.0))
	_battery_id = _place_structure(battery, Vector2(5.0, 4.0))
	_check(
		(
			not str(_first_workbench_id).is_empty()
			and not str(_second_workbench_id).is_empty()
			and not str(_battery_id).is_empty()
		),
		"two Smart Workbenches and one Battery Bank place as distinct valid nodes"
	)
	_check(
		str(_first_workbench_id) < str(_second_workbench_id),
		"fixture consumer IDs define stable deterministic dispatch order"
	)
	var state: Dictionary = _runtime.get_current_state()
	_check(
		(
			(
				str(_device_state(state, _first_workbench_id).get("network_id", ""))
				== str(_device_state(state, _second_workbench_id).get("network_id", ""))
			)
			and (
				str(_device_state(state, _first_workbench_id).get("network_id", ""))
				== str(_device_state(state, _battery_id).get("network_id", ""))
			)
		),
		"both consumers and the battery share one real wireless network"
	)


func _test_multi_consumer_allocation_and_battery_conservation() -> void:
	var first: PlacedStructure = _island.get_placed_structure(_first_workbench_id)
	var second: PlacedStructure = _island.get_placed_structure(_second_workbench_id)
	var battery: PlacedStructure = _island.get_placed_structure(_battery_id)
	if (
		not is_instance_valid(first)
		or not is_instance_valid(second)
		or not is_instance_valid(battery)
	):
		return
	var battery_definition: BuildingDefinition = battery.definition
	var consumer_power_kw: float = first.definition.consumer_power_kw
	var one_consumer_kwh: float = (
		consumer_power_kw * IslandEnergyRuntime.POWER_TICK_SECONDS / 3600.0
	)
	var one_consumer_start_kwh: float = (
		one_consumer_kwh * 1.25 / battery_definition.discharge_efficiency
	)
	_check(
		_set_battery_energy(one_consumer_start_kwh),
		"battery snapshot restores a bounded partial-load dispatch fixture"
	)
	var state_before: Dictionary = _runtime.get_current_state()
	var first_before: Dictionary = _device_state(state_before, _first_workbench_id)
	var second_before: Dictionary = _device_state(state_before, _second_workbench_id)
	var stored_before: float = _runtime.get_battery_energy_kwh(_battery_id)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	var stored_after: float = _runtime.get_battery_energy_kwh(_battery_id)
	var state_after: Dictionary = _runtime.get_current_state()
	_check(
		(
			bool(first_before.get("powered", false))
			and not bool(second_before.get("powered", false))
			and absf(float(state_after.get("consumption_kw", 0.0)) - consumer_power_kw) <= 0.0001
			and absf(float(state_after.get("unserved_kw", 0.0)) - consumer_power_kw) <= 0.0001
		),
		"scarce energy serves the first stable-ID consumer without promising power to the second"
	)
	_check(
		(
			absf(
				(
					(stored_before - stored_after)
					- one_consumer_kwh / battery_definition.discharge_efficiency
				)
			)
			<= ENERGY_EPSILON
		),
		"single-load battery discharge conserves delivered energy with declared conversion losses"
	)

	var two_consumer_start_kwh: float = (
		one_consumer_kwh * 2.25 / battery_definition.discharge_efficiency
	)
	_check(
		_set_battery_energy(two_consumer_start_kwh),
		"battery snapshot restores enough energy for both consumers"
	)
	var two_load_stored_before: float = _runtime.get_battery_energy_kwh(_battery_id)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	var two_load_stored_after: float = _runtime.get_battery_energy_kwh(_battery_id)
	var fully_supplied: Dictionary = _runtime.get_current_state()
	_check(
		(
			bool(_device_state(fully_supplied, _first_workbench_id).get("powered", false))
			and bool(_device_state(fully_supplied, _second_workbench_id).get("powered", false))
			and (
				absf(float(fully_supplied.get("consumption_kw", 0.0)) - consumer_power_kw * 2.0)
				<= 0.0001
			)
		),
		"additional stored energy enables both loads in the same simulation tick"
	)
	_check(
		(
			absf(
				(
					(two_load_stored_before - two_load_stored_after)
					- one_consumer_kwh * 2.0 / battery_definition.discharge_efficiency
				)
			)
			<= ENERGY_EPSILON
		),
		"multi-load battery accounting discharges exactly the sum of served demands"
	)


func _place_structure(building: BuildingDefinition, preferred: Vector2) -> StringName:
	if building == null:
		return &""
	var placement: Dictionary = _find_valid_position(building, preferred)
	if not bool(placement.get("ok", false)):
		return &""
	var structure_id: StringName = _island.allocate_structure_id()
	var result: Dictionary = _island.place_structure(
		building.building_id, structure_id, placement["position"], 0, &"free"
	)
	return structure_id if bool(result.get("ok", false)) else &""


func _find_valid_position(building: BuildingDefinition, preferred: Vector2) -> Dictionary:
	for ring in range(0, 25):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				var position := Vector3(x, _island.get_surface_height(x, z), z)
				var result: Dictionary = _island.can_place_structure(building, position, 0)
				if bool(result.get("ok", false)):
					return {"ok": true, "position": position}
	return {"ok": false}


func _set_battery_energy(stored_kwh: float) -> bool:
	var state: Dictionary = _island.serialize_runtime_state()
	var energy_state: Dictionary = state.get("energy", {})
	var environment_state: Dictionary = energy_state.get("environment", {})
	environment_state["elapsed_seconds"] = 450.0
	environment_state["weather_id"] = str(EnergyContract.WEATHER_CLEAR)
	environment_state["weather_elapsed_seconds"] = 0.0
	environment_state["weather_epoch"] = 0
	energy_state["environment"] = environment_state
	var batteries: Array = energy_state.get("batteries", [])
	for record in batteries:
		if StringName(str(record.get("structure_id", ""))) == _battery_id:
			record["stored_kwh"] = stored_kwh
	energy_state["batteries"] = batteries
	state["energy"] = energy_state
	return _runtime.restore_state(state)


func _device_state(state: Dictionary, structure_id: StringName) -> Dictionary:
	var rows: Variant = state.get("devices", [])
	if not rows is Array:
		return {}
	for row in rows:
		if row is Dictionary and StringName(str(row.get("structure_id", ""))) == structure_id:
			return row
	return {}


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % description)
