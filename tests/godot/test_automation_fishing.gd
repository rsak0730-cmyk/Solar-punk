extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const FISHING_ITEM_PATHS: Array[String] = [
	"res://data/items/sunscale_fish.tres",
	"res://data/items/glassfin.tres",
	"res://data/items/cloudfin.tres",
	"res://data/items/tide_fiber.tres",
]

var _failures: int = 0
var _root_node: Node3D
var _world_manager: WorldManager
var _island: IslandScene
var _fishing_runtime: IslandFishingRuntime
var _automation_runtime: IslandAutomationRuntime
var _energy_runtime: IslandEnergyRuntime
var _catalog: BuildingCatalog
var _transport_id: StringName = &""
var _fishing_drone_id: StringName = &""
var _depot_id: StringName = &""
var _solar_panel_id: StringName = &""


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	await _setup_world()
	if not is_instance_valid(_island) or not is_instance_valid(_automation_runtime):
		push_error("Automation and fishing test world did not initialize.")
		quit(1)
		return
	_catalog = BuildingCatalog.new()
	_check(_catalog.load_default_definitions(), "automation building definitions load")
	await _test_fishing_catalog_and_manual_collection()
	_test_transport_round_trip_and_capacity_guard()
	_test_automation_priority_ordering()
	_test_fishing_drone_delivery()
	_test_automated_sprinkler_water_and_power()
	await _test_automation_panel_preserves_route_drafts()
	_test_extended_session_stability()
	_test_invalid_restore_is_rejected_without_mutation()
	_root_node.queue_free()
	if _failures == 0:
		print("Automation and fishing tests passed.")
	quit(_failures)


func _setup_world() -> void:
	_root_node = Node3D.new()
	_root_node.name = "AutomationFishingTestRoot"
	root.add_child(_root_node)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_root_node.add_child(_world_manager)
	for _frame in range(8):
		await process_frame
		await physics_frame
	_island = _world_manager.get_active_island()
	if _island == null:
		return
	_fishing_runtime = _island.get_fishing_runtime()
	_automation_runtime = _island.get_automation_runtime()
	_energy_runtime = _island.get_energy_runtime()
	var legacy_snapshot: Dictionary = _island.serialize_runtime_state()
	legacy_snapshot.erase("fishing")
	legacy_snapshot.erase("automation")
	_check(
		_island.can_restore_runtime_state(legacy_snapshot),
		"M1-M6 island snapshots without M7 payloads remain compatible"
	)
	_check(
		_island.restore_runtime_state(legacy_snapshot),
		"legacy island restore applies safe M7 defaults"
	)


func _test_fishing_catalog_and_manual_collection() -> void:
	var fishing_catalog := FishingCatalog.new()
	_check(fishing_catalog.load_default_definitions(), "fishing location catalogue loads")
	var definitions: Array[FishingLocationDefinition] = fishing_catalog.get_definitions()
	_check(definitions.size() == 2, "two original fishing locations are registered")
	if definitions.size() != 2:
		return
	var first_items: Array[StringName] = definitions[0].get_item_ids()
	var second_items: Array[StringName] = definitions[1].get_item_ids()
	_check(first_items != second_items, "fishing locations expose different loot tables")
	var first_roll: Dictionary = definitions[0].select_loot(5, _island.definition.seed)
	var repeated_roll: Dictionary = definitions[0].select_loot(5, _island.definition.seed)
	_check(
		first_roll == repeated_roll,
		"location loot selection is deterministic for an island seed and catch ordinal"
	)
	var spots: Array[FishingSpot] = _fishing_runtime.get_spots()
	_check(spots.size() == 2, "island setup creates both authored fishing spots")
	if spots.is_empty():
		return
	var spot: FishingSpot = spots[0]
	var fishing_actor := Node3D.new()
	fishing_actor.name = "ManualFishingTestActor"
	_root_node.add_child(fishing_actor)
	fishing_actor.global_position = spot.global_position
	var inventory := InventorySystem.new()
	inventory.name = "Inventory"
	inventory.owner_id = &"test.player.fishing"
	inventory.starting_slots = 1
	inventory.definition_paths = PackedStringArray(FISHING_ITEM_PATHS)
	fishing_actor.add_child(inventory)
	await process_frame
	var stock_before: int = spot.remaining_catches
	var ordinal_before: int = spot.next_catch_ordinal
	var next_loot: Dictionary = spot.definition.select_loot(ordinal_before, _island.definition.seed)
	var next_item: StringName = StringName(str(next_loot.get("item_id", "")))
	var mismatch_item: StringName = &""
	for item_id in spot.definition.get_item_ids():
		if item_id != next_item:
			mismatch_item = item_id
			break
	var mismatch: Dictionary = spot.collect_catch(inventory, mismatch_item)
	_check(
		not bool(mismatch.get("ok", false)), "a rejected fishing filter does not collect a catch"
	)
	_check(
		spot.remaining_catches == stock_before and spot.next_catch_ordinal == ordinal_before,
		"filter rejection preserves fishing stock and catch ordinal"
	)
	var next_item_definition: ItemDefinition = inventory.get_definition(next_item)
	_check(next_item_definition != null, "the selected catch item is registered in inventory")
	if next_item_definition != null:
		var filled: Dictionary = inventory.add_item(next_item, next_item_definition.max_stack_size)
		_check(bool(filled.get("ok", false)), "single-slot test inventory can be filled")
	var full_result: Dictionary = spot.collect_catch(inventory)
	_check(not bool(full_result.get("ok", false)), "a full inventory rejects a fishing catch")
	_check(
		spot.remaining_catches == stock_before and spot.next_catch_ordinal == ordinal_before,
		"full inventory preserves fishing stock and catch ordinal"
	)
	inventory.reset_to_defaults()
	var catch_result: Dictionary = spot.perform_interaction(fishing_actor)
	_check(bool(catch_result.get("ok", false)), "manual fishing interaction adds a real catch")
	_check(
		str(catch_result.get("feedback", "")).contains("caught"),
		"manual fishing reports catch feedback"
	)
	_check(
		(
			spot.remaining_catches == stock_before - 1
			and spot.next_catch_ordinal == ordinal_before + 1
		),
		"a successful catch consumes one stock unit and advances the ordinal once"
	)
	var regeneration_halfway: float = spot.definition.seconds_per_regenerated_catch * 0.5
	_check(
		spot.advance_time(regeneration_halfway),
		"partial fishing regeneration advances observable timer state"
	)
	var saved_regeneration_elapsed: float = spot.regeneration_elapsed
	var saved_fishing_state: Dictionary = _fishing_runtime.serialize_state()
	spot.remaining_catches = 0
	spot.regeneration_elapsed = 0.0
	spot.next_catch_ordinal += 20
	_check(
		_fishing_runtime.restore_state(saved_fishing_state),
		"fishing state restores from its snapshot"
	)
	_check(
		(
			spot.remaining_catches == stock_before - 1
			and spot.next_catch_ordinal == ordinal_before + 1
			and is_equal_approx(spot.regeneration_elapsed, saved_regeneration_elapsed)
		),
		"fishing restore recovers finite stock, partial timer, and deterministic catch ordinal"
	)
	_check(
		spot.advance_time(
			spot.definition.seconds_per_regenerated_catch - saved_regeneration_elapsed
		),
		"the restored partial timer completes its configured regeneration interval"
	)
	_check(
		spot.remaining_catches == stock_before and spot.next_catch_ordinal == ordinal_before + 1,
		"one regeneration restores exactly one catch without resetting its ordinal"
	)
	spot.remaining_catches = stock_before - 1
	spot.regeneration_elapsed = 0.0
	_fishing_runtime.simulate(1000.0)
	_check(
		(
			spot.remaining_catches == stock_before - 1
			and is_equal_approx(
				spot.regeneration_elapsed, IslandFishingRuntime.MAX_FRAME_SIMULATION_SECONDS
			)
		),
		"fishing simulation bounds a single frame and does not apply unbounded offline time"
	)
	_fishing_runtime.reset_runtime_state()
	inventory.queue_free()


func _test_transport_round_trip_and_capacity_guard() -> void:
	if not _place_transport_fixture():
		return
	var source: HarvestableResourceNode = _island.get_resource_nodes()[0]
	var item_filter: StringName = (
		&"solarworld.material.plant_fiber"
		if source.definition.item_id != &"solarworld.material.plant_fiber"
		else &"solarworld.material.timber_plank"
	)
	var rejected_filter: Dictionary = _automation_runtime.configure_job(
		_transport_id, source.stable_id, _depot_id, item_filter, 1.0, 3
	)
	_check(
		(
			not bool(rejected_filter.get("ok", false))
			and _automation_runtime.get_job(_transport_id).is_empty()
		),
		"a transport route rejects filters not produced by its finite source"
	)
	var drone: PlacedStructure = _island.get_placed_structure(_transport_id)
	var drone_position: Vector3 = drone.position
	drone.position = Vector3(18.0, _island.get_surface_height(18.0, 12.0), 12.0)
	var unreachable: Dictionary = _automation_runtime.configure_job(
		_transport_id, source.stable_id, _depot_id, &"", 1.0, 3
	)
	_check(
		not bool(unreachable.get("ok", false)),
		"a route outside the device's source range cannot be configured"
	)
	drone.position = drone_position
	_energy_runtime.refresh_network_state()
	var initial_state: Dictionary = _automation_runtime.get_current_state()
	var initial_devices: Variant = initial_state.get("devices", [])
	_check(
		initial_devices is Array and initial_devices.size() >= 2,
		"automation presenter exposes the placed drone and depot"
	)
	_check(
		_energy_runtime.is_structure_powered(_transport_id),
		"solar power reaches the transport drone"
	)
	var configured: Dictionary = _automation_runtime.configure_job(
		_transport_id, source.stable_id, _depot_id, &"", 1.0, 3
	)
	_check(
		bool(configured.get("ok", false)), "transport drone accepts a finite source-to-depot route"
	)
	if not bool(configured.get("ok", false)):
		return
	_check(
		_automation_runtime.set_device_enabled(_transport_id, true).get("ok", false),
		"configured transport task can be started"
	)
	_energy_runtime.simulate(1.0)
	_automation_runtime.simulate(1.0)
	var outbound_job: Dictionary = _automation_runtime.get_job(_transport_id)
	_check(
		StringName(str(outbound_job.get("phase", ""))) == AutomationContract.PHASE_TO_SOURCE,
		"the scheduled route starts a visible outbound flight"
	)
	var outbound_snapshot: Dictionary = _island.serialize_runtime_state()
	var outbound_source_uses: int = source.remaining_uses
	_check(
		_island.can_restore_runtime_state(outbound_snapshot),
		"outbound automation snapshot preflights before extraction"
	)
	var solar_panel: PlacedStructure = _island.get_placed_structure(_solar_panel_id)
	var solar_panel_position: Vector3 = solar_panel.position
	var drone_visual: Node3D = drone.get_node_or_null("TransportDroneVisual") as Node3D
	var no_power_visual_position: Vector3 = drone_visual.global_position
	solar_panel.position = Vector3(18.0, _island.get_surface_height(18.0, 12.0), 12.0)
	_energy_runtime.refresh_network_state()
	var flight_progress: float = float(outbound_job.get("progress_seconds", 0.0))
	_automation_runtime.simulate(1.0)
	var unpowered_job: Dictionary = _automation_runtime.get_job(_transport_id)
	_check(
		(
			(not _energy_runtime.is_structure_powered(_transport_id))
			and str(unpowered_job.get("status", "")) == "No power"
			and (
				StringName(str(unpowered_job.get("phase", "")))
				== AutomationContract.PHASE_TO_SOURCE
			)
			and is_equal_approx(float(unpowered_job.get("progress_seconds", -1.0)), flight_progress)
			and _inventory_total(_automation_runtime.get_cargo_inventory(_transport_id)) == 0
			and drone_visual.global_position.is_equal_approx(no_power_visual_position)
		),
		"loss of power pauses outbound progress, preserves stock, and holds the drone visually"
	)
	solar_panel.position = solar_panel_position
	_energy_runtime.refresh_network_state()
	_check(
		_energy_runtime.is_structure_powered(_transport_id),
		"restoring the solar link powers the transport drone again"
	)
	var transit_snapshot: Dictionary = {}
	for _tick in range(60):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		var job: Dictionary = _automation_runtime.get_job(_transport_id)
		if StringName(str(job.get("phase", ""))) == AutomationContract.PHASE_TO_DESTINATION:
			transit_snapshot = _island.serialize_runtime_state()
			break
	_check(
		not transit_snapshot.is_empty(),
		"transport drone extracts real source stock and enters the return phase"
	)
	if transit_snapshot.is_empty():
		return
	_check(
		_island.can_restore_runtime_state(transit_snapshot),
		"inbound automation snapshot preflights with persisted cargo"
	)
	var saved_cargo: InventorySystem = _automation_runtime.get_cargo_inventory(_transport_id)
	var saved_cargo_units: int = _inventory_total(saved_cargo)
	_check(
		saved_cargo_units > 0 and saved_cargo_units <= AutomationContract.MAX_DRONE_CARGO_UNITS,
		"outbound collection places real resources in bounded drone cargo"
	)
	var paused_job: Dictionary = _automation_runtime.get_job(_transport_id)
	var paused_phase: StringName = StringName(str(paused_job.get("phase", "")))
	var paused_progress: float = float(paused_job.get("progress_seconds", 0.0))
	drone_visual = (
		_island.get_placed_structure(_transport_id).get_node_or_null("TransportDroneVisual")
		as Node3D
	)
	var paused_visual_position: Vector3 = drone_visual.global_position
	_check(
		_automation_runtime.set_device_enabled(_transport_id, false).get("ok", false),
		"an in-flight transport task can be paused"
	)
	for _tick in range(120):
		_automation_runtime.simulate(1.0)
	var paused_after: Dictionary = _automation_runtime.get_job(_transport_id)
	var paused_cargo: InventorySystem = _automation_runtime.get_cargo_inventory(_transport_id)
	_check(
		(
			StringName(str(paused_after.get("phase", ""))) == paused_phase
			and is_equal_approx(float(paused_after.get("progress_seconds", -1.0)), paused_progress)
			and _inventory_total(paused_cargo) == saved_cargo_units
			and drone_visual.global_position.is_equal_approx(paused_visual_position)
		),
		"a two-minute paused interval preserves flight progress, cargo, and in-flight visual position"
	)
	_check(
		_automation_runtime.set_device_enabled(_transport_id, true).get("ok", false),
		"a paused transport task can resume"
	)
	var storage: AutomationStorage = _automation_runtime.get_depot_storage(_depot_id)
	for _tick in range(60):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		if is_instance_valid(storage) and storage.get_item_total() > 0:
			break
	_check(
		is_instance_valid(storage) and storage.get_item_total() == saved_cargo_units,
		"drone delivery transfers each cargo unit into depot storage once"
	)
	_automation_runtime.set_device_enabled(_transport_id, false)
	_check(
		_island.restore_runtime_state(outbound_snapshot),
		"outbound flight snapshot restores before source extraction"
	)
	storage = _automation_runtime.get_depot_storage(_depot_id)
	var restored_cargo: InventorySystem = _automation_runtime.get_cargo_inventory(_transport_id)
	drone_visual = (
		_island.get_placed_structure(_transport_id).get_node_or_null("TransportDroneVisual")
		as Node3D
	)
	_check(
		(
			is_instance_valid(storage)
			and storage.get_item_total() == 0
			and _inventory_total(restored_cargo) == 0
			and _island.get_resource_nodes()[0].remaining_uses == outbound_source_uses
			and (
				StringName(str(_automation_runtime.get_job(_transport_id).get("phase", "")))
				== AutomationContract.PHASE_TO_SOURCE
			)
			and drone_visual.global_position.is_equal_approx(no_power_visual_position)
		),
		"outbound restore retains phase and visual position without consuming source stock"
	)
	for _tick in range(60):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		if is_instance_valid(storage) and storage.get_item_total() > 0:
			break
	_check(
		is_instance_valid(storage) and storage.get_item_total() == saved_cargo_units,
		"resumed outbound flight extracts and delivers its source yield exactly once"
	)
	_automation_runtime.set_device_enabled(_transport_id, false)
	_check(_island.restore_runtime_state(transit_snapshot), "inbound flight snapshot restores")
	storage = _automation_runtime.get_depot_storage(_depot_id)
	restored_cargo = _automation_runtime.get_cargo_inventory(_transport_id)
	drone_visual = (
		_island.get_placed_structure(_transport_id).get_node_or_null("TransportDroneVisual")
		as Node3D
	)
	_check(
		(
			is_instance_valid(storage)
			and storage.get_item_total() == 0
			and _inventory_total(restored_cargo) == saved_cargo_units
			and drone_visual.global_position.is_equal_approx(paused_visual_position)
		),
		"inbound restore reconstructs saved cargo and the in-flight visual position"
	)
	for _tick in range(60):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		if is_instance_valid(storage) and storage.get_item_total() > 0:
			break
	_check(
		is_instance_valid(storage) and storage.get_item_total() == saved_cargo_units,
		"replayed inbound snapshot delivers the saved cargo exactly once"
	)
	_automation_runtime.set_device_enabled(_transport_id, false)
	var cargo: InventorySystem = _automation_runtime.get_cargo_inventory(_transport_id)
	if is_instance_valid(storage) and is_instance_valid(cargo):
		storage.inventory.reset_to_defaults()
		cargo.reset_to_defaults()
		var output_item_id: StringName = source.definition.item_id
		var output_definition: ItemDefinition = storage.inventory.get_definition(output_item_id)
		if output_definition == null:
			_check(false, "partial-capacity fixture resolves its source item definition")
			return
		var partial_stack_quantity: int = output_definition.max_stack_size - 1
		var partial_stack: Dictionary = storage.inventory.add_item(
			output_item_id, partial_stack_quantity
		)
		_check(
			bool(partial_stack.get("ok", false)), "partial-capacity fixture leaves one stack slot"
		)
		for slot_index in range(1, storage.inventory.get_slot_count()):
			var fill: Dictionary = storage.inventory.add_item(
				output_item_id, 1, {"test_slot": slot_index}
			)
			_check(
				bool(fill.get("ok", false)), "partial-capacity fixture fills a unique depot slot"
			)
		_check(
			cargo.add_item(output_item_id, 2).get("ok", false),
			"partial-capacity fixture adds a two-unit drone cargo stack"
		)
		var partial_transfer: Dictionary = _automation_runtime._deliver_to_destination(
			_transport_id, _island.get_placed_structure(_depot_id)
		)
		_check(
			(
				not bool(partial_transfer.get("complete", false))
				and int(partial_transfer.get("transferred", 0)) == 1
				and _inventory_total(cargo) == 1
				and (
					storage.inventory.get_item_count(output_item_id)
					== output_definition.max_stack_size
				)
			),
			"partial destination capacity moves only what fits and preserves the remaining cargo"
		)
		storage.inventory.reset_to_defaults()
		cargo.reset_to_defaults()
		_check(
			cargo.add_item(output_item_id, 1).get("ok", false),
			"full-capacity fixture adds drone cargo"
		)
		for slot_index in range(storage.inventory.get_slot_count()):
			var fill: Dictionary = storage.inventory.add_item(
				output_item_id, 1, {"full_slot": slot_index}
			)
			_check(bool(fill.get("ok", false)), "full-capacity fixture fills every depot slot")
		var before_cargo: int = _inventory_total(cargo)
		var blocked: Dictionary = _automation_runtime._deliver_to_destination(
			_transport_id, _island.get_placed_structure(_depot_id)
		)
		_check(
			(
				not bool(blocked.get("complete", false))
				and str(blocked.get("status", "")) == "Storage full"
			),
			"full depot reports a blocked transfer"
		)
		_check(
			_inventory_total(cargo) == before_cargo, "a full depot leaves the drone cargo intact"
		)
		_check(
			(
				not bool(_automation_runtime.can_remove_structure(_depot_id).get("ok", false))
				and not bool(
					_automation_runtime.can_remove_structure(_transport_id).get("ok", false)
				)
			),
			"stored items and cargo preflight structure removal"
		)
		storage.inventory.reset_to_defaults()
		cargo.reset_to_defaults()
		_check(
			(
				not bool(_automation_runtime.can_remove_structure(_depot_id).get("ok", false))
				and not bool(
					_automation_runtime.can_remove_structure(_transport_id).get("ok", false)
				)
			),
			"an empty depot and empty drone remain protected while the route is configured"
		)
	var cleared: Dictionary = _automation_runtime.clear_job(_transport_id)
	drone = _island.get_placed_structure(_transport_id)
	drone_visual = drone.get_node_or_null("TransportDroneVisual") as Node3D
	_check(
		(
			bool(cleared.get("ok", false))
			and _automation_runtime.get_job(_transport_id).is_empty()
			and drone_visual.position.is_equal_approx(Vector3(0.0, 1.35, 0.0))
		),
		"clearing an empty drone task resets its visual to the structure's home position"
	)


func _test_automation_priority_ordering() -> void:
	var priority_test := AutomationPriorityTest.new()
	priority_test.run(
		_island,
		_energy_runtime,
		_automation_runtime,
		_transport_id,
		_depot_id,
		_solar_panel_id,
		Callable(self, "_place_structure"),
		Callable(self, "_check")
	)


func _test_fishing_drone_delivery() -> void:
	if _depot_id == &"" or _solar_panel_id == &"":
		return
	var spots: Array[FishingSpot] = _fishing_runtime.get_spots()
	if spots.is_empty():
		return
	var spot: FishingSpot = spots[0]
	var solar_panel: PlacedStructure = _island.get_placed_structure(_solar_panel_id)
	_fishing_drone_id = _place_structure(
		AutomationContract.FISHING_DRONE_BUILDING_ID,
		Vector2(spot.position.x, spot.position.z - 3.2),
		Vector2(spot.position.x, spot.position.z),
		23.0,
		Vector2(solar_panel.position.x, solar_panel.position.z),
		11.5
	)
	_check(_fishing_drone_id != &"", "Fishing Drone places near an authored fishing spot")
	if _fishing_drone_id == &"":
		return
	_check(
		_energy_runtime.is_structure_powered(_fishing_drone_id),
		"solar power reaches the Fishing Drone"
	)
	var stock_before: int = spot.remaining_catches
	var next_loot: Dictionary = spot.definition.select_loot(
		spot.next_catch_ordinal, _island.definition.seed
	)
	var next_item: StringName = StringName(str(next_loot.get("item_id", "")))
	var rejected_filter: StringName = &""
	for item_id in spot.definition.get_item_ids():
		if item_id != next_item:
			rejected_filter = item_id
			break
	_check(rejected_filter != &"", "fishing location provides a filter mismatch fixture")
	var filtered_route: Dictionary = _automation_runtime.configure_job(
		_fishing_drone_id, spot.stable_id, _depot_id, rejected_filter, 1.0, 1
	)
	_check(bool(filtered_route.get("ok", false)), "Fishing Drone accepts a supported catch filter")
	if not bool(filtered_route.get("ok", false)):
		return
	_check(
		_automation_runtime.set_device_enabled(_fishing_drone_id, true).get("ok", false),
		"filtered Fishing Drone task starts after route configuration"
	)
	var storage: AutomationStorage = _automation_runtime.get_depot_storage(_depot_id)
	for _tick in range(20):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		if (
			str(_automation_runtime.get_job(_fishing_drone_id).get("status", ""))
			== "Filter mismatch"
		):
			break
	_check(
		(
			spot.remaining_catches == stock_before
			and _inventory_total(_automation_runtime.get_cargo_inventory(_fishing_drone_id)) == 0
			and is_instance_valid(storage)
			and storage.get_item_total() == 0
		),
		"filter mismatch preserves fishing stock, drone cargo, and depot storage"
	)
	var unfiltered_route: Dictionary = _automation_runtime.configure_job(
		_fishing_drone_id, spot.stable_id, _depot_id, &"", 1.0, 1
	)
	_check(
		bool(unfiltered_route.get("ok", false)), "Fishing Drone route can resume without a filter"
	)
	var delivered: bool = false
	for _tick in range(60):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
		if is_instance_valid(storage):
			for item_id in spot.definition.get_item_ids():
				if storage.inventory.get_item_count(item_id) > 0:
					delivered = true
					break
		if delivered:
			break
	_check(delivered, "Fishing Drone delivers a real location-specific catch to its depot")
	_check(
		spot.remaining_catches == stock_before - 1, "automated fishing consumes one finite catch"
	)
	_automation_runtime.set_device_enabled(_fishing_drone_id, false)


func _test_automated_sprinkler_water_and_power() -> void:
	var farm_runtime: IslandFarmRuntime = _island.get_farm_runtime()
	var cistern: RaincatchCistern = farm_runtime.get_raincatch_cistern()
	var solar_panel: PlacedStructure = _island.get_placed_structure(_solar_panel_id)
	var sprinkler_id: StringName = _place_structure(
		AutomationContract.SPRINKLER_BUILDING_ID,
		Vector2(cistern.position.x + 3.0, cistern.position.z),
		Vector2(cistern.position.x, cistern.position.z),
		8.5,
		Vector2(solar_panel.position.x, solar_panel.position.z),
		11.5
	)
	_check(sprinkler_id != &"", "automated sprinkler places near the finite cistern")
	if sprinkler_id == &"":
		return
	var sprinkler: PlacedStructure = _island.get_placed_structure(sprinkler_id)
	var near_position: Vector3 = _find_farm_plot_position(
		Vector2(sprinkler.position.x + 2.0, sprinkler.position.z), sprinkler.position, 8.5
	)
	var far_position: Vector3 = _find_farm_plot_position(
		Vector2(sprinkler.position.x + 7.0, sprinkler.position.z), sprinkler.position, 8.5
	)
	_check(
		near_position != Vector3.INF and far_position != Vector3.INF,
		"two eligible crop plot positions are available inside sprinkler range"
	)
	if near_position == Vector3.INF or far_position == Vector3.INF:
		return
	var farming_catalog := FarmingCatalog.new()
	_check(farming_catalog.load_default_definitions(), "farm definitions load for sprinkler test")
	var soil: SoilDefinition = farming_catalog.get_soil(&"solarworld.soil.meadow_loam")
	var crop: CropDefinition = farming_catalog.get_crop(&"solarworld.crop.sunbean")
	if soil == null or crop == null:
		_check(false, "sprinkler test resolves compatible soil and crop definitions")
		return
	var first_id: StringName = farm_runtime.allocate_farm_plot_id()
	var first_added: Dictionary = farm_runtime.add_farm_plot(first_id, soil.soil_id, near_position)
	_check(bool(first_added.get("ok", false)), "sprinkler test creates its first farm plot")
	if not bool(first_added.get("ok", false)):
		return
	var first_plot: FarmPlot = first_added["plot"] as FarmPlot
	var second_id: StringName = farm_runtime.allocate_farm_plot_id()
	var second_added: Dictionary = farm_runtime.add_farm_plot(second_id, soil.soil_id, far_position)
	_check(bool(second_added.get("ok", false)), "sprinkler test creates its second farm plot")
	if not bool(second_added.get("ok", false)):
		return
	var second_plot: FarmPlot = second_added["plot"] as FarmPlot
	for plot in [first_plot, second_plot]:
		var planted: Dictionary = plot.plant_crop(
			crop, farm_runtime.get_crop_conditions(plot.position)
		)
		_check(bool(planted.get("ok", false)), "sprinkler test plants a compatible crop")
		if not bool(planted.get("ok", false)):
			return
	var expected_target: FarmPlot = (
		first_plot
		if (
			sprinkler.position.distance_squared_to(first_plot.position)
			<= sprinkler.position.distance_squared_to(second_plot.position)
		)
		else second_plot
	)
	var other_plot: FarmPlot = second_plot if expected_target == first_plot else first_plot
	var water_before: int = cistern.water_units
	_check(_energy_runtime.is_structure_powered(sprinkler_id), "solar power reaches the sprinkler")
	for _tick in range(8):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
	var sprinkler_state: Dictionary = {}
	for device in _automation_runtime.get_current_state().get("devices", []):
		if StringName(str(device.get("structure_id", ""))) == sprinkler_id:
			sprinkler_state = device
	_check(
		(
			expected_target.moisture >= 0.98
			and other_plot.moisture < 0.98
			and cistern.water_units == water_before - 1
			and (
				StringName(str(sprinkler_state.get("target_plot_id", "")))
				== expected_target.plot_id
			)
		),
		"powered sprinkler spends one finite cistern unit on the nearest dry crop plot only"
	)
	var first_position: Vector3 = first_plot.position
	var second_position: Vector3 = second_plot.position
	first_plot.position = Vector3(
		sprinkler.position.x - 2.0, sprinkler.position.y, sprinkler.position.z
	)
	second_plot.position = Vector3(
		sprinkler.position.x + 2.0, sprinkler.position.y, sprinkler.position.z
	)
	first_plot.moisture = 0.2
	second_plot.moisture = 0.2
	var tie_break_water: int = cistern.water_units
	for _tick in range(8):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
	var tie_break_state: Dictionary = {}
	for device in _automation_runtime.get_current_state().get("devices", []):
		if StringName(str(device.get("structure_id", ""))) == sprinkler_id:
			tie_break_state = device
	_check(
		(
			first_plot.moisture >= 0.98
			and second_plot.moisture < 0.98
			and cistern.water_units == tie_break_water - 1
			and StringName(str(tie_break_state.get("target_plot_id", ""))) == first_plot.plot_id
		),
		"equal-distance sprinkler targets resolve by stable farm-plot ID"
	)
	first_plot.position = Vector3(18.0, _island.get_surface_height(18.0, 12.0), 12.0)
	second_plot.position = Vector3(19.0, _island.get_surface_height(19.0, 12.0), 12.0)
	var out_of_range_water: int = cistern.water_units
	for _tick in range(8):
		_automation_runtime.simulate(1.0)
	var range_state: Dictionary = {}
	for device in _automation_runtime.get_current_state().get("devices", []):
		if StringName(str(device.get("structure_id", ""))) == sprinkler_id:
			range_state = device
	_check(
		(
			cistern.water_units == out_of_range_water
			and str(range_state.get("status", "")) == "No dry plot in range"
		),
		"sprinkler does not spend water when every planted plot is outside its range"
	)
	first_plot.position = first_position
	second_plot.position = second_position
	var solar_panel_position: Vector3 = solar_panel.position
	var dry_moisture: float = 0.2
	expected_target.moisture = dry_moisture
	other_plot.moisture = dry_moisture
	solar_panel.position = Vector3(18.0, _island.get_surface_height(18.0, 12.0), 12.0)
	_energy_runtime.refresh_network_state()
	var no_power_water: int = cistern.water_units
	_automation_runtime.simulate(1.0)
	_check(
		(
			(not _energy_runtime.is_structure_powered(sprinkler_id))
			and cistern.water_units == no_power_water
			and is_equal_approx(expected_target.moisture, dry_moisture)
			and is_equal_approx(other_plot.moisture, dry_moisture)
		),
		"unpowered sprinkler preserves cistern water and crop moisture"
	)
	solar_panel.position = solar_panel_position
	_energy_runtime.refresh_network_state()
	cistern.water_units = 0
	for _tick in range(8):
		_energy_runtime.simulate(1.0)
		_automation_runtime.simulate(1.0)
	var no_water_state: Dictionary = {}
	for device in _automation_runtime.get_current_state().get("devices", []):
		if StringName(str(device.get("structure_id", ""))) == sprinkler_id:
			no_water_state = device
	_check(
		(
			cistern.water_units == 0
			and expected_target.moisture == dry_moisture
			and str(no_water_state.get("status", "")) == "No water"
		),
		"an empty cistern neither waters crops nor reports a successful sprinkler cycle"
	)
	cistern.water_units = no_power_water


func _test_automation_panel_preserves_route_drafts() -> void:
	var panel_test := AutomationPanelDraftTest.new()
	await panel_test.run(_root_node, self, Callable(self, "_check"))


func _test_extended_session_stability() -> void:
	var long_session_test := AutomationLongSessionTest.new()
	long_session_test.run(
		_island,
		_energy_runtime,
		_fishing_runtime,
		_automation_runtime,
		_transport_id,
		_fishing_drone_id,
		_depot_id,
		Callable(self, "_check")
	)


func _test_invalid_restore_is_rejected_without_mutation() -> void:
	var state: Dictionary = _island.serialize_runtime_state()
	var before_uses: int = _island.get_resource_nodes()[0].remaining_uses
	var before_depot_total: int = _automation_runtime.get_depot_storage(_depot_id).get_item_total()
	var automation_state: Dictionary = state.get("automation", {})
	var jobs: Array = automation_state.get("jobs", [])
	_check(not jobs.is_empty(), "restore corruption fixture contains a saved drone task")
	if jobs.is_empty():
		return
	jobs[0]["priority"] = AutomationContract.MAX_PRIORITY + 1
	automation_state["jobs"] = jobs
	state["automation"] = automation_state
	_check(
		not _island.can_restore_runtime_state(state), "out-of-range task priority fails preflight"
	)
	_check(not _island.restore_runtime_state(state), "invalid automation state cannot be restored")
	_check(
		(
			_island.get_resource_nodes()[0].remaining_uses == before_uses
			and (
				_automation_runtime.get_depot_storage(_depot_id).get_item_total()
				== before_depot_total
			)
		),
		"failed preflight leaves live resource and depot state unchanged"
	)
	var invalid_depot_snapshot: Dictionary = _island.serialize_runtime_state()
	var invalid_depot_automation: Dictionary = invalid_depot_snapshot.get("automation", {})
	var depot_states: Array = invalid_depot_automation.get("depots", [])
	_check(not depot_states.is_empty(), "depot corruption fixture contains a saved storage state")
	if not depot_states.is_empty():
		depot_states[0]["schema_version"] = AutomationStorage.AUTOMATION_STORAGE_STATE_VERSION + 1
		invalid_depot_automation["depots"] = depot_states
		invalid_depot_snapshot["automation"] = invalid_depot_automation
		_check(
			not _island.can_restore_runtime_state(invalid_depot_snapshot),
			"unsupported depot-storage schema fails restore preflight"
		)
		_check(
			not _island.restore_runtime_state(invalid_depot_snapshot),
			"malformed depot-storage snapshot cannot be restored"
		)
		_check(
			(
				_island.get_resource_nodes()[0].remaining_uses == before_uses
				and (
					_automation_runtime.get_depot_storage(_depot_id).get_item_total()
					== before_depot_total
				)
			),
			"invalid depot schema leaves resource and storage state unchanged"
		)


func _place_transport_fixture() -> bool:
	var source_nodes: Array[HarvestableResourceNode] = _island.get_resource_nodes()
	if source_nodes.is_empty():
		_check(false, "island has a finite transport source")
		return false
	var source: HarvestableResourceNode = source_nodes[0]
	_solar_panel_id = _place_structure(
		EnergyContract.SOLAR_PANEL_BUILDING_ID,
		Vector2(source.position.x + 3.0, source.position.z + 4.0)
	)
	if _solar_panel_id == &"":
		_check(false, "solar generator places near the transport source")
		return false
	var solar_panel: PlacedStructure = _island.get_placed_structure(_solar_panel_id)
	_transport_id = _place_structure(
		AutomationContract.TRANSPORT_DRONE_BUILDING_ID,
		Vector2(source.position.x + 3.0, source.position.z),
		Vector2(source.position.x, source.position.z),
		23.0,
		Vector2(solar_panel.position.x, solar_panel.position.z),
		11.5
	)
	if _transport_id == &"":
		_check(false, "transport drone places within source and power range")
		return false
	var drone: PlacedStructure = _island.get_placed_structure(_transport_id)
	_depot_id = _place_structure(
		AutomationContract.RESOURCE_DEPOT_BUILDING_ID,
		Vector2(source.position.x + 7.0, source.position.z),
		Vector2(drone.position.x, drone.position.z),
		23.0
	)
	_check(
		_transport_id != &"" and _depot_id != &"" and _solar_panel_id != &"",
		"transport drone, depot and solar generator place on valid island ground"
	)
	return _transport_id != &"" and _depot_id != &"" and _solar_panel_id != &""


func _place_structure(
	building_id: StringName,
	preferred: Vector2,
	first_anchor: Vector2 = Vector2.ZERO,
	first_range: float = -1.0,
	second_anchor: Vector2 = Vector2.ZERO,
	second_range: float = -1.0
) -> StringName:
	var building: BuildingDefinition = _catalog.get_definition(building_id)
	if building == null:
		return &""
	var placement: Dictionary = _find_valid_position(
		building, preferred, first_anchor, first_range, second_anchor, second_range
	)
	if not bool(placement.get("ok", false)):
		return &""
	var structure_id: StringName = _island.allocate_structure_id()
	var result: Dictionary = _island.place_structure(
		building_id, structure_id, placement["position"], 0, &"free"
	)
	return structure_id if bool(result.get("ok", false)) else &""


func _find_valid_position(
	building: BuildingDefinition,
	preferred: Vector2,
	first_anchor: Vector2,
	first_range: float,
	second_anchor: Vector2,
	second_range: float
) -> Dictionary:
	for ring in range(0, 33):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				var horizontal_position := Vector2(x, z)
				if (
					first_range >= 0.0
					and horizontal_position.distance_to(first_anchor) > first_range
				):
					continue
				if (
					second_range >= 0.0
					and horizontal_position.distance_to(second_anchor) > second_range
				):
					continue
				var position := Vector3(x, _island.get_surface_height(x, z), z)
				var result: Dictionary = _island.can_place_structure(building, position, 0)
				if bool(result.get("ok", false)):
					return {"ok": true, "position": position}
	return {"ok": false}


func _find_farm_plot_position(
	preferred: Vector2, sprinkler_position: Vector3, maximum_range: float
) -> Vector3:
	var farm_runtime: IslandFarmRuntime = _island.get_farm_runtime()
	for ring in range(0, 20):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				var position := Vector3(x, _island.get_surface_height(x, z), z)
				if (
					position.distance_to(sprinkler_position) <= maximum_range
					and farm_runtime.can_prepare_farm_plot(position)
				):
					return position
	return Vector3.INF


func _inventory_total(inventory: InventorySystem) -> int:
	if not is_instance_valid(inventory):
		return 0
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % description)
