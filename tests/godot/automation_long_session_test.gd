class_name AutomationLongSessionTest
extends RefCounted


func run(
	island: IslandScene,
	energy_runtime: IslandEnergyRuntime,
	fishing_runtime: IslandFishingRuntime,
	automation_runtime: IslandAutomationRuntime,
	transport_id: StringName,
	fishing_drone_id: StringName,
	depot_id: StringName,
	check: Callable
) -> void:
	if transport_id == &"" or fishing_drone_id == &"" or depot_id == &"":
		check.call(false, "extended-session fixtures include powered transport and fishing devices")
		return
	var source_nodes: Array[HarvestableResourceNode] = island.get_resource_nodes()
	var spots: Array[FishingSpot] = fishing_runtime.get_spots()
	if source_nodes.is_empty() or spots.is_empty():
		check.call(false, "extended-session fixtures include finite resource and fishing sources")
		return
	var storage: AutomationStorage = automation_runtime.get_depot_storage(depot_id)
	var transport_cargo: InventorySystem = automation_runtime.get_cargo_inventory(transport_id)
	var fishing_cargo: InventorySystem = automation_runtime.get_cargo_inventory(fishing_drone_id)
	if (
		not is_instance_valid(storage)
		or not is_instance_valid(storage.inventory)
		or not is_instance_valid(transport_cargo)
		or not is_instance_valid(fishing_cargo)
	):
		check.call(false, "extended-session devices expose valid cargo and depot inventories")
		return
	for device_id in [transport_id, fishing_drone_id]:
		var cargo: InventorySystem = automation_runtime.get_cargo_inventory(device_id)
		if is_instance_valid(cargo):
			cargo.reset_to_defaults()
		if not automation_runtime.get_job(device_id).is_empty():
			automation_runtime.set_device_enabled(device_id, false)
			var cleared: Dictionary = automation_runtime.clear_job(device_id)
			check.call(
				bool(cleared.get("ok", false)),
				"extended-session fixture clears an empty prior task"
			)
	storage.inventory.reset_to_defaults()
	for structure in island.get_placed_structures():
		if (
			structure.definition != null
			and (
				AutomationContract.get_device_kind(structure.definition)
				== AutomationContract.KIND_SPRINKLER
			)
		):
			automation_runtime.set_device_enabled(structure.structure_id, false)

	var source: HarvestableResourceNode = source_nodes[0]
	var spot: FishingSpot = spots[0]
	energy_runtime.refresh_network_state()
	var transport_route: Dictionary = automation_runtime.configure_job(
		transport_id, source.stable_id, depot_id, &"", 2.0, 2
	)
	var fishing_route: Dictionary = automation_runtime.configure_job(
		fishing_drone_id, spot.stable_id, depot_id, &"", 2.0, 1
	)
	check.call(
		bool(transport_route.get("ok", false)) and bool(fishing_route.get("ok", false)),
		"extended-session fixture configures persistent transport and fishing routes"
	)
	if not bool(transport_route.get("ok", false)) or not bool(fishing_route.get("ok", false)):
		return
	check.call(
		(
			bool(automation_runtime.set_device_enabled(transport_id, true).get("ok", false))
			and bool(automation_runtime.set_device_enabled(fishing_drone_id, true).get("ok", false))
		),
		"extended-session transport and fishing tasks can resume"
	)
	var initial_state: Dictionary = island.serialize_runtime_state()
	var paused_transport_job: Dictionary = automation_runtime.get_job(transport_id)
	var paused_fishing_job: Dictionary = automation_runtime.get_job(fishing_drone_id)
	var paused_transport_phase: String = str(paused_transport_job.get("phase", ""))
	var paused_fishing_phase: String = str(paused_fishing_job.get("phase", ""))
	var paused_transport_progress: float = float(paused_transport_job.get("progress_seconds", 0.0))
	var paused_fishing_progress: float = float(paused_fishing_job.get("progress_seconds", 0.0))
	var paused_transport_cargo: int = _inventory_total(transport_cargo)
	var paused_fishing_cargo: int = _inventory_total(fishing_cargo)
	automation_runtime.set_device_enabled(transport_id, false)
	automation_runtime.set_device_enabled(fishing_drone_id, false)
	for _pause_tick in range(120):
		energy_runtime.simulate(1.0)
		fishing_runtime.simulate(1.0)
		automation_runtime.simulate(1.0)
	var transport_after_pause: Dictionary = automation_runtime.get_job(transport_id)
	var fishing_after_pause: Dictionary = automation_runtime.get_job(fishing_drone_id)
	check.call(
		(
			str(transport_after_pause.get("phase", "")) == paused_transport_phase
			and str(fishing_after_pause.get("phase", "")) == paused_fishing_phase
			and is_equal_approx(
				float(transport_after_pause.get("progress_seconds", -1.0)),
				paused_transport_progress
			)
			and is_equal_approx(
				float(fishing_after_pause.get("progress_seconds", -1.0)), paused_fishing_progress
			)
			and _inventory_total(transport_cargo) == paused_transport_cargo
			and _inventory_total(fishing_cargo) == paused_fishing_cargo
		),
		"two virtual minutes paused preserves both device phases, progress, and cargo"
	)
	check.call(
		island.restore_runtime_state(initial_state),
		"long-session fixture restores its enabled tasks after the paused interval"
	)
	storage = automation_runtime.get_depot_storage(depot_id)
	transport_cargo = automation_runtime.get_cargo_inventory(transport_id)
	fishing_cargo = automation_runtime.get_cargo_inventory(fishing_drone_id)
	spot = fishing_runtime.get_spots()[0]
	var initial_energy_state: Dictionary = energy_runtime.serialize_state()
	var initial_environment: Dictionary = initial_energy_state.get("environment", {})
	var initial_elapsed: float = float(initial_environment.get("elapsed_seconds", 0.0))
	var initial_catch_ordinal: int = spot.next_catch_ordinal
	const SESSION_SECONDS: int = 3600
	var session_started_usec: int = Time.get_ticks_usec()
	for tick in range(SESSION_SECONDS):
		energy_runtime.simulate(1.0)
		fishing_runtime.simulate(1.0)
		automation_runtime.simulate(1.0)
		if (tick + 1) % 600 == 0:
			var checkpoint: Dictionary = island.serialize_runtime_state()
			check.call(
				island.can_restore_runtime_state(checkpoint),
				(
					"%d-minute accelerated-session checkpoint passes restore preflight"
					% int((tick + 1) / 60)
				)
			)
	var session_elapsed_msec: float = float(Time.get_ticks_usec() - session_started_usec) / 1000.0
	print(
		(
			"M7 reliability stress: simulated %d in-game seconds in %.1f ms of headless test time."
			% [SESSION_SECONDS, session_elapsed_msec]
		)
	)
	var final_state: Dictionary = island.serialize_runtime_state()
	var final_energy_state: Dictionary = energy_runtime.serialize_state()
	var final_environment: Dictionary = final_energy_state.get("environment", {})
	check.call(
		is_equal_approx(
			float(final_environment.get("elapsed_seconds", 0.0)) - initial_elapsed,
			float(SESSION_SECONDS)
		),
		"one accelerated in-game hour advances the deterministic energy clock exactly once"
	)
	check.call(
		spot.next_catch_ordinal > initial_catch_ordinal,
		"extended automation completes repeated finite fishing catches without ordinal rollback"
	)
	check.call(
		(
			spot.remaining_catches >= 0
			and spot.remaining_catches <= spot.definition.stock_capacity
			and spot.regeneration_elapsed >= 0.0
			and spot.regeneration_elapsed < spot.definition.seconds_per_regenerated_catch
		),
		"extended fishing regeneration remains within finite stock and timer bounds"
	)
	check.call(
		(
			_inventory_total(transport_cargo) <= AutomationContract.MAX_DRONE_CARGO_UNITS
			and _inventory_total(fishing_cargo) <= AutomationContract.MAX_DRONE_CARGO_UNITS
		),
		"extended-session cargo remains within both device capacities"
	)
	check.call(
		island.can_restore_runtime_state(final_state),
		"one-hour active-session snapshot passes full persistence preflight"
	)
	if not island.can_restore_runtime_state(final_state):
		return
	var saved_ordinal: int = spot.next_catch_ordinal
	var saved_stock: int = spot.remaining_catches
	var saved_depot_total: int = storage.get_item_total()
	var saved_transport_phase: String = str(
		automation_runtime.get_job(transport_id).get("phase", "")
	)
	var saved_fishing_phase: String = str(
		automation_runtime.get_job(fishing_drone_id).get("phase", "")
	)
	var restored: bool = island.restore_runtime_state(final_state)
	check.call(restored, "one-hour automation/fishing/energy state restores after preflight")
	if not restored:
		return
	spot = fishing_runtime.get_spots()[0]
	storage = automation_runtime.get_depot_storage(depot_id)
	check.call(
		(
			spot.next_catch_ordinal == saved_ordinal
			and spot.remaining_catches == saved_stock
			and storage.get_item_total() == saved_depot_total
			and (
				str(automation_runtime.get_job(transport_id).get("phase", ""))
				== saved_transport_phase
			)
			and (
				str(automation_runtime.get_job(fishing_drone_id).get("phase", ""))
				== saved_fishing_phase
			)
		),
		"long-session restore preserves fish stock/ordinal, depot inventory, and both task phases"
	)
	var restored_snapshot: Dictionary = island.serialize_runtime_state()
	check.call(
		island.can_restore_runtime_state(restored_snapshot),
		"restored long-session snapshot remains valid for another save cycle"
	)


func _inventory_total(inventory: InventorySystem) -> int:
	if not is_instance_valid(inventory):
		return 0
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total
