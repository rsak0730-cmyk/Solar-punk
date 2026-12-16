class_name IslandEnergyRuntime
extends Node

signal energy_state_changed(state: Dictionary)

const POWER_TICK_SECONDS: float = 1.0
const MAX_FRAME_SIMULATION_SECONDS: float = 5.0
const SAVE_DIRTY_INTERVAL_SECONDS: float = 10.0
const ENERGY_EPSILON: float = 0.000001
const WIND_CUT_IN_MPS: float = 2.5
const WIND_RATED_MPS: float = 10.0
const WIND_CUT_OUT_MPS: float = 22.0

var island: IslandScene
var _building_catalog: BuildingCatalog
var _visualizer: EnergyNetworkVisualizer
var _environment: RenewableEnvironment = RenewableEnvironment.new()
var _battery_energy_kwh: Dictionary = {}
var _device_states: Dictionary = {}
var _structure_lookup: Dictionary = {}
var _node_to_network: Dictionary = {}
var _adjacency: Dictionary = {}
var _network_states: Array[Dictionary] = []
var _connections: Array[Dictionary] = []
var _simulation_accumulator: float = 0.0
var _dirty_accumulator: float = 0.0
var _last_reported_state: Dictionary = {}


func configure(
	island_owner: IslandScene,
	building_catalog: BuildingCatalog,
	visualizer: EnergyNetworkVisualizer
) -> bool:
	if island_owner == null:
		push_error("IslandEnergyRuntime requires a non-null island owner.")
		return false
	if island_owner.definition == null:
		push_error("IslandEnergyRuntime requires an island definition.")
		return false
	if building_catalog == null:
		push_error("IslandEnergyRuntime requires a building catalogue.")
		return false
	island = island_owner
	_building_catalog = building_catalog
	_visualizer = visualizer
	_environment.configure(island_owner.definition.seed)
	refresh_network_state()
	return true


func get_environment() -> RenewableEnvironment:
	return _environment


func get_current_state() -> Dictionary:
	return _last_reported_state.duplicate(true)


func get_battery_energy_kwh(structure_id: StringName) -> float:
	return float(_battery_energy_kwh.get(structure_id, 0.0))


func get_total_stored_energy_kwh() -> float:
	var total: float = 0.0
	for energy in _battery_energy_kwh.values():
		total += float(energy)
	return total


func is_structure_powered(structure_id: StringName) -> bool:
	return bool(_device_states.get(structure_id, {}).get("powered", false))


func is_station_powered(station_id: StringName, structure_id: StringName = &"") -> bool:
	if station_id == &"hand" or station_id == &"solarworld.station.field_workbench":
		return true
	var structure: PlacedStructure = null
	if structure_id != &"":
		structure = _structure_lookup.get(structure_id) as PlacedStructure
	else:
		for candidate in _structure_lookup.values():
			var placed: PlacedStructure = candidate as PlacedStructure
			if (
				placed.definition != null
				and placed.definition.workstation_id == station_id
				and is_structure_powered(placed.structure_id)
			):
				return true
	return (
		is_instance_valid(structure)
		and structure.definition != null
		and structure.definition.workstation_id == station_id
		and is_structure_powered(structure.structure_id)
	)


func get_environment_state() -> Dictionary:
	return {
		"time_of_day_hours": _environment.get_time_of_day_hours(),
		"weather_id": str(_environment.get_weather_id()),
		"weather": _environment.get_weather_name(),
		"sunlight_factor": _environment.get_daylight_factor(),
		"wind_speed_mps": _environment.get_wind_speed_mps(),
		"wind_direction": _environment.get_wind_direction(),
	}


func simulate(delta_seconds: float) -> void:
	if not is_finite(delta_seconds) or delta_seconds <= 0.0 or not is_instance_valid(island):
		return
	var bounded_delta: float = minf(delta_seconds, MAX_FRAME_SIMULATION_SECONDS)
	_simulation_accumulator += bounded_delta
	_dirty_accumulator += bounded_delta
	while _simulation_accumulator >= POWER_TICK_SECONDS:
		_simulation_accumulator -= POWER_TICK_SECONDS
		_environment.advance(POWER_TICK_SECONDS)
		_run_network_step(POWER_TICK_SECONDS, true)
		if _dirty_accumulator >= SAVE_DIRTY_INTERVAL_SECONDS:
			_dirty_accumulator = 0.0
			island.mark_runtime_state_changed()


func refresh_network_state() -> void:
	if not is_instance_valid(island) or not is_instance_valid(_building_catalog):
		return
	_reconcile_battery_records()
	_rebuild_network_topology()
	_run_network_step(POWER_TICK_SECONDS, false)


func set_visualization_enabled(enabled: bool) -> void:
	if not is_instance_valid(_visualizer):
		return
	_visualizer.set_visualization_enabled(enabled)
	_visualizer.update_connections(_connections, _structure_lookup)


func serialize_state() -> Dictionary:
	var batteries: Array[Dictionary] = []
	var structure_ids: Array[String] = []
	for structure_id in _battery_energy_kwh.keys():
		structure_ids.append(str(structure_id))
	structure_ids.sort()
	for structure_id in structure_ids:
		(
			batteries
			. append(
				{
					"structure_id": structure_id,
					"stored_kwh": float(_battery_energy_kwh[StringName(structure_id)]),
				}
			)
		)
	return {
		"schema_version": EnergyContract.ENERGY_SCHEMA_VERSION,
		"environment": _environment.serialize_state(),
		"batteries": batteries,
	}


func can_restore_state(state: Variant, structure_states: Variant) -> bool:
	if not state is Dictionary or not structure_states is Array:
		return false
	if not state.has("energy"):
		return true
	var energy_state: Variant = state.get("energy", null)
	if not energy_state is Dictionary:
		return false
	var raw_schema: Variant = energy_state.get("schema_version", null)
	var environment_state: Variant = energy_state.get("environment", null)
	var raw_batteries: Variant = energy_state.get("batteries", null)
	if (
		not _is_integer(raw_schema)
		or int(raw_schema) != EnergyContract.ENERGY_SCHEMA_VERSION
		or not _environment.can_restore_state(environment_state)
		or not raw_batteries is Array
	):
		return false
	var expected_batteries: Dictionary = {}
	for structure_state in structure_states:
		if not structure_state is Dictionary:
			return false
		var raw_building_id: Variant = structure_state.get("building_id", null)
		var raw_structure_id: Variant = structure_state.get("structure_id", null)
		if typeof(raw_building_id) != TYPE_STRING or typeof(raw_structure_id) != TYPE_STRING:
			return false
		var building: BuildingDefinition = _building_catalog.get_definition(
			StringName(raw_building_id)
		)
		if building == null:
			return false
		if building.energy_role == EnergyContract.ROLE_BATTERY:
			if expected_batteries.has(raw_structure_id):
				return false
			expected_batteries[raw_structure_id] = building
	var seen_batteries: Dictionary = {}
	for battery_state in raw_batteries:
		if not battery_state is Dictionary:
			return false
		var raw_id: Variant = battery_state.get("structure_id", null)
		var raw_energy: Variant = battery_state.get("stored_kwh", null)
		if (
			typeof(raw_id) != TYPE_STRING
			or not expected_batteries.has(raw_id)
			or seen_batteries.has(raw_id)
			or not _is_number(raw_energy)
		):
			return false
		var capacity: float = (
			(expected_batteries[raw_id] as BuildingDefinition).storage_capacity_kwh
		)
		if float(raw_energy) < 0.0 or float(raw_energy) > capacity + ENERGY_EPSILON:
			return false
		seen_batteries[raw_id] = true
	return seen_batteries.size() == expected_batteries.size()


func restore_state(state: Dictionary) -> bool:
	if not state.has("energy"):
		reset_runtime_state()
		return true
	if not can_restore_state(state, state.get("structures", [])):
		return false
	var energy_state: Dictionary = state["energy"]
	if not _environment.restore_state(energy_state["environment"]):
		return false
	_battery_energy_kwh.clear()
	for battery_state in energy_state["batteries"]:
		_battery_energy_kwh[StringName(battery_state["structure_id"])] = float(
			battery_state["stored_kwh"]
		)
	_simulation_accumulator = 0.0
	_dirty_accumulator = 0.0
	refresh_network_state()
	return true


func reset_runtime_state() -> void:
	_battery_energy_kwh.clear()
	_device_states.clear()
	_network_states.clear()
	_connections.clear()
	_node_to_network.clear()
	_adjacency.clear()
	_environment.configure(island.definition.seed if is_instance_valid(island) else 1)
	refresh_network_state()


func _run_network_step(delta_seconds: float, mutate_storage: bool) -> void:
	_reconcile_battery_records()
	_rebuild_network_topology()
	_device_states.clear()
	var generator_outputs: Dictionary = {}
	var total_generation_kw: float = 0.0
	var requested_consumption_kw: float = 0.0
	var total_consumption_kw: float = 0.0
	var total_battery_capacity_kwh: float = 0.0
	var environment_state: Dictionary = get_environment_state()
	for structure in _structure_lookup.values():
		var placed: PlacedStructure = structure as PlacedStructure
		var definition: BuildingDefinition = placed.definition
		var structure_id: StringName = placed.structure_id
		var output_kw: float = _generator_output_kw(placed, environment_state)
		if definition.energy_role in [EnergyContract.ROLE_SOLAR, EnergyContract.ROLE_WIND]:
			generator_outputs[structure_id] = output_kw
			total_generation_kw += output_kw
		if definition.energy_role == EnergyContract.ROLE_CONSUMER:
			requested_consumption_kw += definition.consumer_power_kw
		if definition.energy_role == EnergyContract.ROLE_BATTERY:
			total_battery_capacity_kwh += definition.storage_capacity_kwh
		_device_states[structure_id] = {
			"structure_id": str(structure_id),
			"building_id": str(definition.building_id),
			"display_name": definition.display_name,
			"role": str(definition.energy_role),
			"network_id": str(_node_to_network.get(structure_id, "")),
			"connected": not _adjacency.get(structure_id, []).is_empty(),
			"powered": false,
			"status": "Offline",
			"output_kw": output_kw,
			"power_kw": 0.0,
			"stored_kwh": float(_battery_energy_kwh.get(structure_id, 0.0)),
			"capacity_kwh": definition.storage_capacity_kwh,
			"charge_fraction": 0.0,
			"wind_speed_mps": float(environment_state.get("wind_speed_mps", 0.0)),
		}

	for network in _network_states:
		var node_ids: Array = network["node_ids"]
		var battery_structures: Array[PlacedStructure] = []
		var consumer_structures: Array[PlacedStructure] = []
		var network_generation_kw: float = 0.0
		for node_id_value in node_ids:
			var node_id: StringName = StringName(node_id_value)
			var placed: PlacedStructure = _structure_lookup[node_id] as PlacedStructure
			var definition: BuildingDefinition = placed.definition
			if definition.energy_role in [EnergyContract.ROLE_SOLAR, EnergyContract.ROLE_WIND]:
				network_generation_kw += float(generator_outputs.get(node_id, 0.0))
			elif definition.energy_role == EnergyContract.ROLE_BATTERY:
				battery_structures.append(placed)
			elif definition.energy_role == EnergyContract.ROLE_CONSUMER:
				consumer_structures.append(placed)
		battery_structures.sort_custom(
			func(first: PlacedStructure, second: PlacedStructure) -> bool:
				return str(first.structure_id) < str(second.structure_id)
		)
		consumer_structures.sort_custom(
			func(first: PlacedStructure, second: PlacedStructure) -> bool:
				return str(first.structure_id) < str(second.structure_id)
		)
		var dispatch_seconds: float = maxf(delta_seconds, POWER_TICK_SECONDS)
		var generated_energy_kwh: float = network_generation_kw * dispatch_seconds / 3600.0
		var generation_pool_kwh: float = generated_energy_kwh
		var battery_available_kwh: Dictionary = {}
		var planned_battery_draw_kwh: Dictionary = {}
		var available_energy_kwh: float = generated_energy_kwh
		var network_has_source: bool = network_generation_kw > ENERGY_EPSILON
		for battery in battery_structures:
			var battery_id: StringName = battery.structure_id
			var available_kwh: float = _battery_deliverable_kwh(battery, dispatch_seconds)
			battery_available_kwh[battery_id] = available_kwh
			planned_battery_draw_kwh[battery_id] = 0.0
			available_energy_kwh += available_kwh
			network_has_source = (
				network_has_source
				or float(_battery_energy_kwh.get(battery_id, 0.0)) > ENERGY_EPSILON
			)
		network["has_source"] = network_has_source
		var powered_ids: Dictionary = {}
		var discharged_ids: Dictionary = {}
		for consumer in consumer_structures:
			var demand_kwh: float = (
				consumer.definition.consumer_power_kw * dispatch_seconds / 3600.0
			)
			if demand_kwh > available_energy_kwh + ENERGY_EPSILON:
				continue
			var candidate_generation_kwh: float = generation_pool_kwh
			var candidate_battery_available: Dictionary = battery_available_kwh.duplicate()
			var candidate_battery_draw: Dictionary = planned_battery_draw_kwh.duplicate()
			var from_generation_kwh: float = minf(candidate_generation_kwh, demand_kwh)
			candidate_generation_kwh -= from_generation_kwh
			var remaining_demand_kwh: float = demand_kwh - from_generation_kwh
			for battery in battery_structures:
				if remaining_demand_kwh <= ENERGY_EPSILON:
					break
				var battery_id: StringName = battery.structure_id
				var battery_available: float = float(
					candidate_battery_available.get(battery_id, 0.0)
				)
				var delivered_kwh: float = minf(remaining_demand_kwh, battery_available)
				candidate_battery_available[battery_id] = battery_available - delivered_kwh
				candidate_battery_draw[battery_id] = (
					float(candidate_battery_draw.get(battery_id, 0.0)) + delivered_kwh
				)
				remaining_demand_kwh -= delivered_kwh
			if remaining_demand_kwh > ENERGY_EPSILON:
				continue
			powered_ids[consumer.structure_id] = true
			generation_pool_kwh = candidate_generation_kwh
			battery_available_kwh = candidate_battery_available
			planned_battery_draw_kwh = candidate_battery_draw
			available_energy_kwh = maxf(0.0, available_energy_kwh - demand_kwh)
		var powered_consumption_kw: float = 0.0
		for consumer in consumer_structures:
			var structure_id: StringName = consumer.structure_id
			var device_state: Dictionary = _device_states[structure_id]
			var demand_kw: float = consumer.definition.consumer_power_kw
			var is_powered: bool = powered_ids.has(structure_id)
			if is_powered:
				powered_consumption_kw += demand_kw
			device_state["powered"] = is_powered
			device_state["power_kw"] = demand_kw if is_powered else 0.0
			device_state["status"] = (
				"Powered" if is_powered else _consumer_offline_reason(consumer, network)
			)
			_device_states[structure_id] = device_state
		if mutate_storage:
			for battery in battery_structures:
				var battery_id: StringName = battery.structure_id
				var delivered_kwh: float = float(planned_battery_draw_kwh.get(battery_id, 0.0))
				if delivered_kwh <= ENERGY_EPSILON:
					continue
				var definition: BuildingDefinition = battery.definition
				var stored_before_kwh: float = float(_battery_energy_kwh.get(battery_id, 0.0))
				var stored_used_kwh: float = delivered_kwh / definition.discharge_efficiency
				_battery_energy_kwh[battery_id] = maxf(0.0, stored_before_kwh - stored_used_kwh)
				discharged_ids[battery_id] = true
			if generation_pool_kwh > ENERGY_EPSILON:
				generation_pool_kwh = _charge_batteries(
					battery_structures, generation_pool_kwh, dispatch_seconds
				)
		total_consumption_kw += powered_consumption_kw
		for battery in battery_structures:
			var battery_state: Dictionary = _device_states[battery.structure_id]
			var stored_kwh: float = float(_battery_energy_kwh.get(battery.structure_id, 0.0))
			var stored_before_kwh: float = float(battery_state.get("stored_kwh", stored_kwh))
			var capacity_kwh: float = battery.definition.storage_capacity_kwh
			var battery_status: String = "Holding charge"
			if not network["has_neighbors"].get(battery.structure_id, false):
				battery_status = "Isolated"
			elif discharged_ids.has(battery.structure_id):
				battery_status = "Discharging"
			elif stored_kwh > stored_before_kwh + ENERGY_EPSILON:
				battery_status = "Charging"
			elif stored_kwh >= capacity_kwh - ENERGY_EPSILON:
				battery_status = "Full"
			elif stored_kwh <= ENERGY_EPSILON:
				battery_status = "Empty"
			battery_state["stored_kwh"] = stored_kwh
			battery_state["capacity_kwh"] = capacity_kwh
			battery_state["charge_fraction"] = stored_kwh / capacity_kwh
			battery_state["status"] = battery_status
			battery_state["powered"] = stored_kwh > ENERGY_EPSILON
			_device_states[battery.structure_id] = battery_state
		network["generation_kw"] = network_generation_kw
		network["consumption_kw"] = powered_consumption_kw
		network["requested_kw"] = _network_requested_kw(consumer_structures)
		network["has_source"] = network_has_source
		network["status"] = "Energized" if network_has_source else "No source"
		for node_id_value in node_ids:
			var node_id: StringName = StringName(node_id_value)
			var placed: PlacedStructure = _structure_lookup[node_id] as PlacedStructure
			var device_state: Dictionary = _device_states[node_id]
			if (
				placed.definition.energy_role
				in [EnergyContract.ROLE_SOLAR, EnergyContract.ROLE_WIND]
			):
				device_state["powered"] = float(device_state["output_kw"]) > ENERGY_EPSILON
				device_state["status"] = _generator_status(placed, environment_state)
				if not bool(device_state["connected"]):
					device_state["status"] = str(device_state["status"]) + " · Unlinked"
			elif placed.definition.energy_role == EnergyContract.ROLE_RELAY:
				device_state["powered"] = network_has_source
				device_state["status"] = "Relaying" if network_has_source else "Waiting for source"
			_device_states[node_id] = device_state

	for connection in _connections:
		var component_id: StringName = StringName(
			_node_to_network.get(StringName(connection["from_id"]), "")
		)
		for network in _network_states:
			if StringName(network["network_id"]) == component_id:
				connection["powered"] = bool(network.get("has_source", false))
				break

	_apply_energy_states_to_structures()
	_publish_current_state(
		total_generation_kw,
		total_consumption_kw,
		requested_consumption_kw,
		total_battery_capacity_kwh,
		environment_state
	)


func _reconcile_battery_records() -> void:
	if not is_instance_valid(island):
		return
	var expected: Dictionary = {}
	for structure in island.get_placed_structures():
		if (
			structure.definition != null
			and structure.definition.energy_role == EnergyContract.ROLE_BATTERY
		):
			expected[structure.structure_id] = structure
			if not _battery_energy_kwh.has(structure.structure_id):
				_battery_energy_kwh[structure.structure_id] = 0.0
	for structure_id in _battery_energy_kwh.keys():
		if not expected.has(structure_id):
			_battery_energy_kwh.erase(structure_id)


func _rebuild_network_topology() -> void:
	_structure_lookup.clear()
	_node_to_network.clear()
	_adjacency.clear()
	_network_states.clear()
	_connections.clear()
	var nodes: Array[PlacedStructure] = []
	for structure in island.get_placed_structures():
		if (
			structure.definition == null
			or not EnergyContract.is_energy_role(structure.definition.energy_role)
		):
			continue
		nodes.append(structure)
		_structure_lookup[structure.structure_id] = structure
	nodes.sort_custom(
		func(first: PlacedStructure, second: PlacedStructure) -> bool:
			return str(first.structure_id) < str(second.structure_id)
	)
	for structure in nodes:
		_adjacency[structure.structure_id] = []
	for left_index in range(nodes.size()):
		var first: PlacedStructure = nodes[left_index]
		for right_index in range(left_index + 1, nodes.size()):
			var second: PlacedStructure = nodes[right_index]
			var link_range: float = minf(
				first.definition.connection_range_m, second.definition.connection_range_m
			)
			if first.position.distance_to(second.position) > link_range:
				continue
			(_adjacency[first.structure_id] as Array).append(second.structure_id)
			(_adjacency[second.structure_id] as Array).append(first.structure_id)
			(
				_connections
				. append(
					{
						"from_id": str(first.structure_id),
						"to_id": str(second.structure_id),
						"powered": false,
					}
				)
			)
	var visited: Dictionary = {}
	for structure in nodes:
		var root_id: StringName = structure.structure_id
		if visited.has(root_id):
			continue
		var queue: Array[StringName] = [root_id]
		var component_ids: Array[StringName] = []
		visited[root_id] = true
		while not queue.is_empty():
			var current_id: StringName = queue.pop_front()
			component_ids.append(current_id)
			for neighbor_value in _adjacency.get(current_id, []):
				var neighbor_id: StringName = StringName(neighbor_value)
				if visited.has(neighbor_id):
					continue
				visited[neighbor_id] = true
				queue.append(neighbor_id)
		component_ids.sort_custom(
			func(first_id: StringName, second_id: StringName) -> bool:
				return str(first_id) < str(second_id)
		)
		var network_id: StringName = StringName(
			"solarworld.energy.network.%s" % str(component_ids[0])
		)
		var has_neighbors: Dictionary = {}
		for node_id in component_ids:
			_node_to_network[node_id] = network_id
			has_neighbors[node_id] = not (_adjacency.get(node_id, []) as Array).is_empty()
		(
			_network_states
			. append(
				{
					"network_id": network_id,
					"node_ids": component_ids,
					"has_neighbors": has_neighbors,
					"generation_kw": 0.0,
					"consumption_kw": 0.0,
					"requested_kw": 0.0,
					"has_source": false,
					"status": "No source",
				}
			)
		)


func _generator_output_kw(structure: PlacedStructure, environment_state: Dictionary) -> float:
	var definition: BuildingDefinition = structure.definition
	var effective_rating: float = definition.rated_output_kw * definition.generator_efficiency
	if definition.energy_role == EnergyContract.ROLE_SOLAR:
		var local_shade_factor: float = 1.0
		var ambient_sunlight: float = island.definition.ambient_sunlight
		var farm_runtime: IslandFarmRuntime = island.get_farm_runtime()
		if is_instance_valid(farm_runtime) and ambient_sunlight > ENERGY_EPSILON:
			var local_sunlight: float = float(
				farm_runtime.get_crop_conditions(structure.position).get(
					"sunlight", ambient_sunlight
				)
			)
			local_shade_factor = clampf(local_sunlight / ambient_sunlight, 0.0, 1.0)
		var irradiance: float = _environment.get_solar_irradiance(
			ambient_sunlight, local_shade_factor
		)
		return effective_rating * irradiance
	if definition.energy_role == EnergyContract.ROLE_WIND:
		var wind_speed: float = float(environment_state.get("wind_speed_mps", 0.0))
		if wind_speed < WIND_CUT_IN_MPS or wind_speed >= WIND_CUT_OUT_MPS:
			return 0.0
		if wind_speed >= WIND_RATED_MPS:
			return effective_rating
		var normalized_speed: float = (
			(wind_speed - WIND_CUT_IN_MPS) / (WIND_RATED_MPS - WIND_CUT_IN_MPS)
		)
		return effective_rating * pow(clampf(normalized_speed, 0.0, 1.0), 3.0)
	return 0.0


func _generator_status(structure: PlacedStructure, environment_state: Dictionary) -> String:
	var definition: BuildingDefinition = structure.definition
	var output_kw: float = float(
		_device_states.get(structure.structure_id, {}).get("output_kw", 0.0)
	)
	if definition.energy_role == EnergyContract.ROLE_SOLAR:
		if float(environment_state.get("sunlight_factor", 0.0)) <= ENERGY_EPSILON:
			return "No sunlight"
		if output_kw <= ENERGY_EPSILON:
			return "Weather shaded"
		if output_kw < definition.rated_output_kw * definition.generator_efficiency * 0.35:
			return "Low sunlight"
		return "Generating"
	var wind_speed: float = float(environment_state.get("wind_speed_mps", 0.0))
	if wind_speed >= WIND_CUT_OUT_MPS:
		return "Safety cut-out"
	if wind_speed < WIND_CUT_IN_MPS:
		return "Calm wind"
	if output_kw < definition.rated_output_kw * definition.generator_efficiency * 0.90:
		return "Weather-limited"
	return "Rated output"


func _battery_deliverable_kwh(battery: PlacedStructure, duration_seconds: float) -> float:
	var definition: BuildingDefinition = battery.definition
	var stored_kwh: float = float(_battery_energy_kwh.get(battery.structure_id, 0.0))
	var rate_limit_kwh: float = definition.maximum_discharge_kw * duration_seconds / 3600.0
	return minf(stored_kwh * definition.discharge_efficiency, rate_limit_kwh)


func _charge_batteries(
	batteries: Array[PlacedStructure], surplus_kwh: float, duration_seconds: float
) -> float:
	var remaining_kwh: float = maxf(0.0, surplus_kwh)
	for battery in batteries:
		if remaining_kwh <= ENERGY_EPSILON:
			break
		var definition: BuildingDefinition = battery.definition
		var stored_kwh: float = float(_battery_energy_kwh.get(battery.structure_id, 0.0))
		var input_rate_limit_kwh: float = definition.maximum_charge_kw * duration_seconds / 3600.0
		var input_capacity_limit_kwh: float = (
			(definition.storage_capacity_kwh - stored_kwh) / definition.charge_efficiency
		)
		var input_kwh: float = minf(
			remaining_kwh, minf(input_rate_limit_kwh, input_capacity_limit_kwh)
		)
		if input_kwh <= ENERGY_EPSILON:
			continue
		_battery_energy_kwh[battery.structure_id] = minf(
			definition.storage_capacity_kwh, stored_kwh + input_kwh * definition.charge_efficiency
		)
		remaining_kwh -= input_kwh
	return remaining_kwh


func _consumer_offline_reason(consumer: PlacedStructure, network: Dictionary) -> String:
	if not bool(network["has_neighbors"].get(consumer.structure_id, false)):
		return "No source in range"
	if not bool(network.get("has_source", false)):
		return "No generation or stored power"
	return "Insufficient supply"


func _network_requested_kw(consumers: Array[PlacedStructure]) -> float:
	var total: float = 0.0
	for consumer in consumers:
		total += consumer.definition.consumer_power_kw
	return total


func _apply_energy_states_to_structures() -> void:
	for structure_id in _structure_lookup.keys():
		var placed: PlacedStructure = _structure_lookup[structure_id] as PlacedStructure
		placed.set_energy_state(_device_states.get(structure_id, {}))


func _publish_current_state(
	generation_kw: float,
	consumption_kw: float,
	requested_consumption_kw: float,
	battery_capacity_kwh: float,
	environment_state: Dictionary
) -> void:
	for raw_structure_id in _device_states.keys():
		var structure_id: StringName = StringName(raw_structure_id)
		var device_state: Dictionary = _device_states[structure_id]
		for network in _network_states:
			if StringName(network["network_id"]) == StringName(device_state.get("network_id", "")):
				device_state["network_status"] = str(network.get("status", "No source"))
				break
		_device_states[structure_id] = device_state
	var device_rows: Array[Dictionary] = []
	var structure_ids: Array[String] = []
	for structure_id in _device_states.keys():
		structure_ids.append(str(structure_id))
	structure_ids.sort()
	for structure_id in structure_ids:
		device_rows.append(_device_states[StringName(structure_id)].duplicate(true))
	var energized_networks: int = 0
	for network in _network_states:
		if bool(network.get("has_source", false)):
			energized_networks += 1
	var network_status: String
	if _network_states.is_empty():
		network_status = "No energy structures"
	elif energized_networks == _network_states.size():
		network_status = "All %d network(s) energized" % _network_states.size()
	elif energized_networks > 0:
		network_status = "%d/%d network(s) energized" % [energized_networks, _network_states.size()]
	else:
		network_status = "No generation or stored energy"
	var state: Dictionary = {
		"generation_kw": generation_kw,
		"consumption_kw": consumption_kw,
		"requested_consumption_kw": requested_consumption_kw,
		"unserved_kw": maxf(0.0, requested_consumption_kw - consumption_kw),
		"stored_energy_kwh": get_total_stored_energy_kwh(),
		"battery_capacity_kwh": battery_capacity_kwh,
		"network_count": _network_states.size(),
		"network_status": network_status,
		"weather": str(environment_state.get("weather", "Unknown")),
		"weather_id": str(environment_state.get("weather_id", "")),
		"time_of_day_hours": float(environment_state.get("time_of_day_hours", 0.0)),
		"sunlight_factor": float(environment_state.get("sunlight_factor", 0.0)),
		"wind_speed_mps": float(environment_state.get("wind_speed_mps", 0.0)),
		"devices": device_rows,
		"connections": _connections.duplicate(true),
	}
	if state != _last_reported_state:
		_last_reported_state = state.duplicate(true)
		energy_state_changed.emit(_last_reported_state.duplicate(true))
	if is_instance_valid(_visualizer):
		_visualizer.update_connections(_connections, _structure_lookup)


func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number


func _is_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))
