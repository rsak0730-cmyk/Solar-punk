class_name AutomationStatePresenter
extends RefCounted


func build_current_state(
	island: IslandScene,
	fishing_runtime: IslandFishingRuntime,
	jobs: Dictionary,
	sprinkler_states: Dictionary,
	depot_storage: Dictionary,
	cargo_inventories: Dictionary,
	power_check: Callable
) -> Dictionary:
	var devices: Array[Dictionary] = []
	var sources: Array[Dictionary] = []
	var destinations: Array[Dictionary] = []
	var depots: Array[Dictionary] = []
	if not is_instance_valid(island):
		return {
			"devices": devices, "sources": sources, "destinations": destinations, "depots": depots
		}
	for structure in island.get_placed_structures():
		if structure.definition == null:
			continue
		var kind: StringName = AutomationContract.get_device_kind(structure.definition)
		match kind:
			AutomationContract.KIND_DEPOT:
				var storage: AutomationStorage = (
					depot_storage.get(structure.structure_id) as AutomationStorage
				)
				var item_count: int = storage.get_item_total() if is_instance_valid(storage) else 0
				var row: Dictionary = {
					"structure_id": str(structure.structure_id),
					"display_name":
					(
						"%s · %s"
						% [structure.definition.display_name, _short_id(structure.structure_id)]
					),
					"kind": str(AutomationContract.KIND_DEPOT),
					"powered": true,
					"configured": true,
					"enabled": false,
					"status": "Storage ready",
					"cargo_quantity": 0,
					"cargo_capacity": 0,
					"item_count": item_count,
					"slot_capacity":
					storage.inventory.get_slot_count() if is_instance_valid(storage) else 0,
					"nearby": _is_player_near_depot(island, structure),
				}
				depots.append(row)
				destinations.append(row.duplicate(true))
				devices.append(row.duplicate(true))
			AutomationContract.KIND_TRANSPORT, AutomationContract.KIND_FISHING:
				var job: Dictionary = jobs.get(structure.structure_id, {})
				var cargo: InventorySystem = (
					cargo_inventories.get(structure.structure_id) as InventorySystem
				)
				var cargo_count: int = _inventory_total(cargo)
				(
					devices
					. append(
						{
							"structure_id": str(structure.structure_id),
							"building_id": str(structure.definition.building_id),
							"display_name": structure.definition.display_name,
							"kind": str(kind),
							"powered": bool(power_check.call(structure.structure_id)),
							"configured": not job.is_empty(),
							"enabled": bool(job.get("enabled", false)),
							"source_id": str(job.get("source_id", "")),
							"destination_id": str(job.get("destination_id", "")),
							"filter_item_id": str(job.get("filter_item_id", "")),
							"interval_seconds": float(job.get("interval_seconds", 10.0)),
							"priority": int(job.get("priority", 0)),
							"phase": str(job.get("phase", AutomationContract.PHASE_WAITING)),
							"status": str(job.get("status", "Unconfigured")),
							"progress_seconds": float(job.get("progress_seconds", 0.0)),
							"trip_duration_seconds": float(job.get("trip_duration_seconds", 0.0)),
							"cargo_quantity": cargo_count,
							"cargo_capacity": AutomationContract.MAX_DRONE_CARGO_UNITS,
							"last_transfer_quantity": int(job.get("last_transfer_quantity", 0)),
							"task_range_m": structure.definition.task_range_m,
						}
					)
				)
			AutomationContract.KIND_SPRINKLER:
				var sprinkler: Dictionary = sprinkler_states.get(structure.structure_id, {})
				var farm_runtime: IslandFarmRuntime = island.get_farm_runtime()
				var cistern: RaincatchCistern = (
					farm_runtime.get_raincatch_cistern()
					if is_instance_valid(farm_runtime)
					else null
				)
				(
					devices
					. append(
						{
							"structure_id": str(structure.structure_id),
							"building_id": str(structure.definition.building_id),
							"display_name": structure.definition.display_name,
							"kind": str(kind),
							"powered": bool(power_check.call(structure.structure_id)),
							"configured": true,
							"enabled": bool(sprinkler.get("enabled", true)),
							"status": str(sprinkler.get("status", "Scheduled")),
							"interval_seconds": float(sprinkler.get("interval_seconds", 8.0)),
							"priority": 0,
							"target_plot_id": str(sprinkler.get("target_plot_id", "")),
							"water_units":
							(
								cistern.get_available_water_units()
								if is_instance_valid(cistern)
								else 0
							),
							"task_range_m": structure.definition.task_range_m,
						}
					)
				)
	for node in island.get_resource_nodes():
		if node.definition == null:
			continue
		(
			sources
			. append(
				{
					"source_id": str(node.stable_id),
					"display_name":
					(
						"%s · %d/%d"
						% [
							node.definition.display_name,
							node.remaining_uses,
							node.definition.harvest_uses,
						]
					),
					"kind": str(AutomationContract.KIND_TRANSPORT),
					"item_ids": [str(node.definition.item_id)],
				}
			)
		)
	if is_instance_valid(fishing_runtime):
		for spot in fishing_runtime.get_spots():
			if spot.definition == null:
				continue
			var fish_item_ids: Array[String] = []
			for item_id in spot.definition.get_item_ids():
				fish_item_ids.append(str(item_id))
			(
				sources
				. append(
					{
						"source_id": str(spot.stable_id),
						"display_name":
						(
							"%s · %d/%d"
							% [
								spot.definition.display_name,
								spot.remaining_catches,
								spot.definition.stock_capacity,
							]
						),
						"kind": str(AutomationContract.KIND_FISHING),
						"item_ids": fish_item_ids,
					}
				)
			)
	return {
		"devices": devices,
		"sources": sources,
		"destinations": destinations,
		"depots": depots,
	}


func _inventory_total(inventory: InventorySystem) -> int:
	if not is_instance_valid(inventory):
		return 0
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total


func _is_player_near_depot(island: IslandScene, depot: PlacedStructure) -> bool:
	var player: Node3D = island.get_tree().get_first_node_in_group("player_character") as Node3D
	return (
		is_instance_valid(player)
		and player.global_position.distance_to(depot.global_position) <= 4.5
	)


func _short_id(value: StringName) -> String:
	var text: String = str(value)
	var last_part: String = text.get_slice(".", text.get_slice_count(".") - 1)
	return last_part if not last_part.is_empty() else text
