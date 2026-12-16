class_name AutomationPriorityTest
extends RefCounted


func run(
	island: IslandScene,
	energy_runtime: IslandEnergyRuntime,
	automation_runtime: IslandAutomationRuntime,
	transport_id: StringName,
	depot_id: StringName,
	solar_panel_id: StringName,
	place_structure: Callable,
	check: Callable
) -> void:
	var initial_state: Dictionary = island.serialize_runtime_state()
	var source_nodes: Array[HarvestableResourceNode] = island.get_resource_nodes()
	var solar_panel: PlacedStructure = island.get_placed_structure(solar_panel_id)
	if (
		source_nodes.is_empty()
		or not is_instance_valid(solar_panel)
		or not is_instance_valid(island.get_placed_structure(transport_id))
	):
		check.call(false, "priority fixture has a source, powered transport drone and solar panel")
		return
	var source: HarvestableResourceNode = source_nodes[0]
	var second_drone_id: StringName = StringName(
		place_structure.call(
			AutomationContract.TRANSPORT_DRONE_BUILDING_ID,
			Vector2(source.position.x + 4.0, source.position.z + 1.5),
			Vector2(source.position.x, source.position.z),
			23.0,
			Vector2(solar_panel.position.x, solar_panel.position.z),
			11.5
		)
	)
	check.call(second_drone_id != &"", "priority fixture places a second transport drone")
	if second_drone_id == &"":
		return
	energy_runtime.refresh_network_state()
	automation_runtime.refresh_structures()
	var first_route: Dictionary = automation_runtime.configure_job(
		transport_id, source.stable_id, depot_id, &"", 10.0, 1
	)
	var second_route: Dictionary = automation_runtime.configure_job(
		second_drone_id, source.stable_id, depot_id, &"", 10.0, 9
	)
	check.call(
		bool(first_route.get("ok", false)) and bool(second_route.get("ok", false)),
		"two powered drones can be configured for one finite shared source"
	)
	if not bool(first_route.get("ok", false)) or not bool(second_route.get("ok", false)):
		island.restore_runtime_state(initial_state)
		return
	var both_powered: bool = (
		energy_runtime.is_structure_powered(transport_id)
		and energy_runtime.is_structure_powered(second_drone_id)
	)
	check.call(both_powered, "both priority fixtures receive solar power")
	if not both_powered:
		island.restore_runtime_state(initial_state)
		return
	check.call(
		(
			bool(automation_runtime.set_device_enabled(transport_id, true).get("ok", false))
			and bool(automation_runtime.set_device_enabled(second_drone_id, true).get("ok", false))
		),
		"both priority fixture tasks can be started"
	)
	var first_cargo: InventorySystem = automation_runtime.get_cargo_inventory(transport_id)
	var second_cargo: InventorySystem = automation_runtime.get_cargo_inventory(second_drone_id)
	var storage: AutomationStorage = automation_runtime.get_depot_storage(depot_id)
	if (
		not is_instance_valid(first_cargo)
		or not is_instance_valid(second_cargo)
		or not is_instance_valid(storage)
		or not is_instance_valid(storage.inventory)
	):
		check.call(false, "priority fixture initializes both cargo inventories and depot storage")
		island.restore_runtime_state(initial_state)
		return
	first_cargo.reset_to_defaults()
	second_cargo.reset_to_defaults()
	storage.inventory.reset_to_defaults()
	source.remaining_uses = 1
	source._apply_depletion_visual()
	var lower_priority_job: Dictionary = automation_runtime.get_job(transport_id)
	lower_priority_job["phase"] = str(AutomationContract.PHASE_TO_SOURCE)
	lower_priority_job["progress_seconds"] = 1.0
	lower_priority_job["trip_duration_seconds"] = 1.0
	lower_priority_job["status"] = "Outbound"
	automation_runtime._jobs[transport_id] = lower_priority_job
	var higher_priority_job: Dictionary = automation_runtime.get_job(second_drone_id)
	higher_priority_job["phase"] = str(AutomationContract.PHASE_TO_SOURCE)
	higher_priority_job["progress_seconds"] = 1.0
	higher_priority_job["trip_duration_seconds"] = 1.0
	higher_priority_job["status"] = "Outbound"
	automation_runtime._jobs[second_drone_id] = higher_priority_job
	automation_runtime._run_job_steps(1.0)
	check.call(
		_inventory_total(first_cargo) > 0 and _inventory_total(second_cargo) == 0,
		"lower numeric task priority wins a shared finite source before a higher value"
	)

	first_cargo.reset_to_defaults()
	second_cargo.reset_to_defaults()
	source.remaining_uses = 1
	source._apply_depletion_visual()
	lower_priority_job = automation_runtime.get_job(transport_id)
	lower_priority_job["priority"] = 4
	lower_priority_job["phase"] = str(AutomationContract.PHASE_TO_SOURCE)
	lower_priority_job["progress_seconds"] = 1.0
	lower_priority_job["trip_duration_seconds"] = 1.0
	lower_priority_job["status"] = "Outbound"
	higher_priority_job = automation_runtime.get_job(second_drone_id)
	higher_priority_job["priority"] = 4
	higher_priority_job["phase"] = str(AutomationContract.PHASE_TO_SOURCE)
	higher_priority_job["progress_seconds"] = 1.0
	higher_priority_job["trip_duration_seconds"] = 1.0
	higher_priority_job["status"] = "Outbound"
	automation_runtime._jobs.clear()
	automation_runtime._jobs[second_drone_id] = higher_priority_job
	automation_runtime._jobs[transport_id] = lower_priority_job
	automation_runtime._run_job_steps(1.0)
	check.call(
		_inventory_total(first_cargo) > 0 and _inventory_total(second_cargo) == 0,
		"equal-priority tasks use stable ascending structure-ID order, not insertion order"
	)
	check.call(
		island.restore_runtime_state(initial_state),
		"scheduler-order fixtures restore their original finite source and empty tasks"
	)


func _inventory_total(inventory: InventorySystem) -> int:
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total
