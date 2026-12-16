extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player_rig.tscn")
const FOUNDATION_HUD_SCRIPT: Script = preload("res://scripts/ui/foundation_hud.gd")
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/saving/save_manager.gd")
const FARMING_SYSTEM_SCRIPT: Script = preload("res://scripts/farming/farming_system.gd")
const ANIMAL_SYSTEM_SCRIPT: Script = preload("res://scripts/animals/animal_system.gd")
const CRAFTING_SYSTEM_SCRIPT: Script = preload("res://scripts/crafting/crafting_system.gd")
const INVENTORY_SYSTEM_SCRIPT: Script = preload("res://scripts/inventory/inventory_system.gd")
const MEADOW_SOIL_ID: StringName = &"solarworld.soil.meadow_loam"
const CANOPY_SOIL_ID: StringName = &"solarworld.soil.canopy_loam"
const SUNBEAN_ID: StringName = &"solarworld.crop.sunbean"
const CLOUDROOT_ID: StringName = &"solarworld.crop.cloudroot"
const SUNBEAN_SEED_ID: StringName = &"solarworld.seed.sunbean"
const CLOUDBULB_ID: StringName = &"solarworld.crop_item.cloudroot_bulb"
const POD_ID: StringName = &"solarworld.crop_item.sunbean_pod"
const WATER_ID: StringName = &"solarworld.liquid.rainwater_flask"
const CAN_ID: StringName = &"solarworld.tool.watering_can"
const MEAL_ID: StringName = &"solarworld.food.forager_meal"
const FIBER_ID: StringName = &"solarworld.material.plant_fiber"
const TRUFFLE_ID: StringName = &"solarworld.animal_product.sunspore_truffle"
const MEAL_RECIPE_ID: StringName = &"solarworld.recipe.forager_meal"
const SPECIES_ID: StringName = &"solarworld.animal.mossback_forager"

var _failures: int = 0
var _game: Node3D
var _world_manager: WorldManager
var _island: IslandScene
var _farm_runtime: IslandFarmRuntime
var _player: PlayerController
var _hud: FoundationHUD
var _farming: FarmingSystem
var _animals: AnimalSystem
var _crafting: CraftingSystem
var _save_manager: Node


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_game = Node3D.new()
	_game.name = "FarmingAnimalsTestRoot"
	root.add_child(_game)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_game.add_child(_world_manager)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_game.add_child(_player)
	_hud = FOUNDATION_HUD_SCRIPT.new() as FoundationHUD
	_hud.name = "HUD"
	_game.add_child(_hud)
	_save_manager = SAVE_MANAGER_SCRIPT.new()
	_save_manager.set(
		"storage_root", "user://solarworld_m5_farm_animals_%d" % Time.get_ticks_usec()
	)
	_save_manager.call("set_active_slot", 1)
	_save_manager.call("set_autosave_enabled", false)
	root.add_child(_save_manager)
	await process_frame
	await physics_frame
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(5)
	_island = _world_manager.get_active_island()
	_farm_runtime = _island.get_farm_runtime() if _island != null else null
	_check(_island != null, "the authored home island loads for M5 gameplay")
	if _island == null:
		quit(1)
		return
	_farming = FARMING_SYSTEM_SCRIPT.new() as FarmingSystem
	_farming.name = "FarmingSystemTest"
	_game.add_child(_farming)
	_animals = ANIMAL_SYSTEM_SCRIPT.new() as AnimalSystem
	_animals.name = "AnimalSystemTest"
	_game.add_child(_animals)
	_crafting = CRAFTING_SYSTEM_SCRIPT.new() as CraftingSystem
	_crafting.name = "CraftingSystemTest"
	_game.add_child(_crafting)
	_check(
		_farming.configure(_player, _world_manager),
		"validated farm catalogue configures against live inventory"
	)
	_check(
		_animals.configure(_player, _world_manager),
		"animal system configures against live inventory"
	)
	_farming.set_process(false)
	_connect_farm_ui()
	await process_frame
	_test_definition_catalogues()
	await _test_farm_panel_responsiveness()
	var starter_result: Dictionary = _farming.claim_starter_pack()
	_check(
		bool(starter_result.get("ok", false)),
		"the one-time farm starter kit is delivered atomically"
	)
	_check(
		(
			_player.inventory.get_item_count(SUNBEAN_SEED_ID) == 4
			and _player.inventory.get_item_count(&"solarworld.seed.cloudroot") == 4
			and _player.inventory.get_item_count(WATER_ID) == 8
			and _player.inventory.get_item_count(CAN_ID) == 1
			and _player.inventory.get_item_count(MEAL_ID) == 2
		),
		"starter kit registers real seed, water, tool, and animal-feed inventory items"
	)
	var duplicate_starter: Dictionary = _farming.claim_starter_pack()
	_check(
		(
			bool(duplicate_starter.get("ok", false))
			and not bool(duplicate_starter.get("granted", true))
			and _player.inventory.get_item_count(WATER_ID) == 8
		),
		"the starter kit cannot be claimed twice"
	)
	var sunbean_plot: FarmPlot = await _test_plot_preparation_and_growth()
	var cloudroot_plot: FarmPlot = await _test_second_crop_and_recovery()
	var cloudroot_plot_id: StringName = (
		cloudroot_plot.plot_id if is_instance_valid(cloudroot_plot) else &""
	)
	await _test_harvest_capacity(sunbean_plot)
	await _test_animal_behaviour_and_invitation()
	_test_farm_crafting_and_storage()
	_test_save_load_and_legacy_compatibility()
	cloudroot_plot = _farm_runtime.get_farm_plot(cloudroot_plot_id)
	if is_instance_valid(cloudroot_plot):
		var reached_plot: bool = await _move_player_to_plot(cloudroot_plot)
		_check(reached_plot, "player can reach the restored crop plot for removal")
		var removed_crop: Dictionary = _farming.remove_crop(cloudroot_plot.plot_id)
		_check(
			bool(removed_crop.get("ok", false)),
			"a crop can be explicitly removed without yielding produce"
		)
		var removed_plot: Dictionary = _farming.remove_plot(cloudroot_plot.plot_id)
		_check(bool(removed_plot.get("ok", false)), "an empty prepared soil plot can be cleared")
	else:
		_check(false, "the Cloudroot plot is restored with its stable ID before cleanup")
	_test_malformed_runtime_data()
	if _failures == 0:
		print("Farming, Animals, M5 Persistence, and Farm UI tests passed.")
	else:
		push_error("Farming and Animals tests failed: %d" % _failures)
	_game.queue_free()
	_save_manager.queue_free()
	await process_frame
	quit(_failures)


func _connect_farm_ui() -> void:
	_hud.set_farming_options(
		_farming.get_crops(),
		_farming.get_soils(),
		_farming.selected_crop_id,
		_farming.selected_soil_id
	)
	_hud.farm_crop_selected.connect(_farming.set_selected_crop)
	_hud.farm_soil_selected.connect(_farming.set_selected_soil)
	_farming.farm_state_changed.connect(_hud.update_farming_state)
	_hud.farm_panel_toggled.connect(_farming.set_panel_open)


func _find_crop_option(crop_id: StringName) -> int:
	for index in range(_hud._farm_crop_option.item_count):
		if StringName(str(_hud._farm_crop_option.get_item_metadata(index))) == crop_id:
			return index
	return -1


func _test_definition_catalogues() -> void:
	_check(_farming.get_soils().size() == 2, "two distinct soil definitions load")
	_check(_farming.get_crops().size() == 2, "two compatible but distinct crop definitions load")
	_check(
		(
			_farming.catalog.get_soil(MEADOW_SOIL_ID).is_valid()
			and _farming.catalog.get_soil(CANOPY_SOIL_ID).is_valid()
		),
		"soil fertility and water-retention definitions validate"
	)
	_check(
		(
			_farming.catalog.get_crop(SUNBEAN_ID).is_valid()
			and _farming.catalog.get_crop(CLOUDROOT_ID).is_valid()
		),
		"crop growth timers, produce, sunlight, moisture, and climate ranges validate"
	)
	_check(
		_animals.get_species().size() == 1 and _animals.get_species()[0].species_id == SPECIES_ID,
		"the original Mossback forager behaviour definition loads"
	)
	_check(
		_crafting.catalog.get_recipe(MEAL_RECIPE_ID) != null,
		"farm harvest integrates with the reusable hand-crafting recipe catalogue"
	)
	var authored_animals: Array[FarmAnimal] = _farm_runtime.get_animals()
	_check(authored_animals.size() == 1, "an authored Mossback animal spawns on safe island ground")
	if not authored_animals.is_empty():
		_check(
			authored_animals[0].get_node_or_null("MossbackVisual") != null,
			"animal presentation uses an original procedural pig-inspired model"
		)
		_player.global_position = authored_animals[0].global_position + Vector3(1.5, 0.0, 0.0)
		_check(
			authored_animals[0].is_interaction_available(_player),
			"the authored animal exposes the reusable interaction contract in range"
		)


func _test_farm_panel_responsiveness() -> void:
	_check(InputMap.has_action("farm_panel"), "Farm panel exposes a keyboard input action")
	_hud.update_farming_state(_farming.get_current_state())
	_hud.show_farm_panel(true)
	await process_frame
	_hud._layout_responsive_ui()
	_check(
		(
			_hud._farm_panel.visible
			and _hud._farm_crop_option.item_count == 2
			and _hud._farm_soil_option.item_count == 2
		),
		"touch-friendly farm panel exposes responsive crop and soil selection"
	)
	var cloudroot_index: int = _find_crop_option(CLOUDROOT_ID)
	_hud._on_farm_crop_option_selected(cloudroot_index)
	_check(
		cloudroot_index >= 0 and _farming.selected_crop_id == CLOUDROOT_ID,
		"crop selector routes its stable ID to FarmingSystem"
	)
	_hud._on_farm_crop_option_selected(_find_crop_option(SUNBEAN_ID))
	_hud.show_farm_panel(false)
	_hud._layout_responsive_ui()
	var viewport_size: Vector2 = _hud.get_viewport().get_visible_rect().size
	var farm_panel_rect: Rect2 = _hud._farm_panel.get_global_rect()
	_check(
		(
			farm_panel_rect.position.x >= 0.0
			and farm_panel_rect.end.x <= viewport_size.x
			and farm_panel_rect.position.y >= 0.0
			and farm_panel_rect.end.y <= viewport_size.y
		),
		"responsive farm panel remains fully inside the rendered viewport"
	)


func _test_plot_preparation_and_growth() -> FarmPlot:
	var missing_plot: Dictionary = _farming.plant_selected_crop(
		&"solarworld.island.solstice_reach.farmplot.missing"
	)
	_check(not bool(missing_plot.get("ok", false)), "planting without a prepared plot is rejected")
	_farming.set_selected_soil(MEADOW_SOIL_ID)
	var initial_plot_position := Vector3(0.0, _island.get_surface_height(0.0, 6.0), 6.0)
	_player.global_position = _island.to_global(initial_plot_position + Vector3.UP)
	_player.velocity = Vector3.ZERO
	var fiber_before: int = _player.inventory.get_item_count(FIBER_ID)
	var prepared: Dictionary = _farming.prepare_plot(initial_plot_position, MEADOW_SOIL_ID)
	_check(
		bool(prepared.get("ok", false)), "valid meadow soil can be prepared on safe, level ground"
	)
	if not bool(prepared.get("ok", false)):
		return null
	var plot_id: StringName = StringName(str(prepared["plot_id"]))
	var plot: FarmPlot = _farm_runtime.get_farm_plot(plot_id)
	_check(
		(
			plot != null
			and plot.soil_id == MEADOW_SOIL_ID
			and _player.inventory.get_item_count(FIBER_ID) == fiber_before - 1
		),
		"soil preparation charges exactly one real plant-fiber item and registers its plot"
	)
	var workbench: BuildingDefinition = (
		load("res://data/buildings/field_workbench.tres") as BuildingDefinition
	)
	_check(
		not _farm_runtime.can_place_building(workbench, plot.position, 0),
		"structure placement clearance reserves space around prepared crop soil"
	)
	var seed_before: int = _player.inventory.get_item_count(SUNBEAN_SEED_ID)
	_farming.set_selected_crop(CLOUDROOT_ID)
	var invalid_crop: Dictionary = _farming.plant_selected_crop(plot_id)
	_check(
		(
			not bool(invalid_crop.get("ok", false))
			and _player.inventory.get_item_count(SUNBEAN_SEED_ID) == seed_before
		),
		"soil-incompatible crop planting never consumes a Sunbean seed"
	)
	_farming.set_selected_crop(SUNBEAN_ID)
	var reached_plot: bool = await _move_player_to_plot(plot)
	_check(reached_plot, "player can safely move beside the prepared plot")
	var planted: Dictionary = _farming.plant_selected_crop(plot_id)
	_check(
		(
			bool(planted.get("ok", false))
			and plot.crop_id == SUNBEAN_ID
			and _player.inventory.get_item_count(SUNBEAN_SEED_ID) == seed_before - 1
		),
		"validated Sunbean planting atomically consumes one matching seed"
	)
	if not bool(planted.get("ok", false)):
		return plot
	var conditions: Dictionary = _farm_runtime.get_crop_conditions(plot.position)
	var initial_health: float = plot.health
	plot.advance_time(5.0, conditions)
	_check(
		plot.health < initial_health and is_equal_approx(plot.growth_progress, 0.0),
		"an unwatered seed becomes stressed and does not grow"
	)
	var water_before: int = _player.inventory.get_item_count(WATER_ID)
	_player.inventory.remove_item(CAN_ID, 1)
	var no_can: Dictionary = _farming.water_target_plot(plot_id)
	_check(
		(
			not bool(no_can.get("ok", false))
			and _player.inventory.get_item_count(WATER_ID) == water_before
		),
		"watering is rejected without the actual watering-can inventory item"
	)
	_player.inventory.add_item(CAN_ID, 1)
	var watered: Dictionary = _farming.water_target_plot(plot_id)
	_check(
		(
			bool(watered.get("ok", false))
			and _player.inventory.get_item_count(WATER_ID) == water_before - 1
			and is_equal_approx(plot.moisture, 1.0)
		),
		"watering consumes one real rainwater flask only when the can and plot validate"
	)
	var health_before_recovery: float = plot.health
	plot.advance_time(5.0, conditions)
	_check(
		plot.growth_progress > 0.03 and plot.health > health_before_recovery,
		"watering advances a growth stage and recovers crop health"
	)
	var growth_before_timer: float = plot.growth_progress
	for _second in range(4):
		_island._process(1.0)
	_check(
		plot.growth_progress > growth_before_timer,
		"active-island simulation advances crop growth from its real timer"
	)
	var unhealthy_conditions: Dictionary = {
		"environment_id": "solarworld.environment.unknown",
		"sunlight": 0.1,
		"temperature_c": 5.0,
	}
	var health_before_stress: float = plot.health
	plot.advance_time(10.0, unhealthy_conditions)
	_check(
		plot.health < health_before_stress, "unsuitable environmental conditions reduce crop health"
	)
	plot.advance_time(10.0, conditions)
	_check(
		plot.health >= health_before_stress,
		"restored light, climate, and water allow crop recovery"
	)
	plot.advance_time(100.0, conditions)
	_check(
		plot.is_harvestable(),
		"the mature growth stage becomes harvestable after its configured timer"
	)
	return plot


func _test_second_crop_and_recovery() -> FarmPlot:
	_farming.set_selected_soil(CANOPY_SOIL_ID)
	var candidate_sites: Array[Vector2] = [
		Vector2(4.0, 10.0),
		Vector2(6.0, 10.0),
		Vector2(4.0, 12.0),
		Vector2(6.0, 12.0),
		Vector2(8.0, 8.0),
		Vector2(8.0, 10.0),
		Vector2(10.0, 8.0),
		Vector2(12.0, 8.0),
	]
	var second_plot_position := Vector3.ZERO
	for candidate in candidate_sites:
		var local_position := Vector3(
			candidate.x, _island.get_surface_height(candidate.x, candidate.y), candidate.y
		)
		if (
			_farm_runtime.can_prepare_farm_plot(local_position)
			and (
				float(_farm_runtime.get_crop_conditions(local_position).get("sunlight", 1.0))
				<= 0.72
			)
		):
			second_plot_position = local_position
			break
	if second_plot_position == Vector3.ZERO:
		_check(false, "a safe, shaded canopy-soil site is available")
		return null
	_player.global_position = _island.to_global(second_plot_position + Vector3.UP * 0.12)
	var prepared: Dictionary = _farming.prepare_plot(second_plot_position, CANOPY_SOIL_ID)
	_check(
		bool(prepared.get("ok", false)),
		"a second, distinct canopy soil plot can be prepared: " + str(prepared.get("error", ""))
	)
	if not bool(prepared.get("ok", false)):
		return null
	var plot: FarmPlot = _farm_runtime.get_farm_plot(StringName(str(prepared["plot_id"])))
	_farming.set_selected_crop(SUNBEAN_ID)
	var seed_before: int = _player.inventory.get_item_count(SUNBEAN_SEED_ID)
	var wrong_soil: Dictionary = _farming.plant_selected_crop(plot.plot_id)
	_check(
		(
			not bool(wrong_soil.get("ok", false))
			and _player.inventory.get_item_count(SUNBEAN_SEED_ID) == seed_before
		),
		"soil-incompatible crop selection is rejected without losing its seed"
	)
	_farming.set_selected_crop(CLOUDROOT_ID)
	await _move_player_to_plot(plot)
	var conditions: Dictionary = _farm_runtime.get_crop_conditions(plot.position)
	_check(
		float(conditions.get("sunlight", 1.0)) <= 0.72,
		"nearby canopy shade provides the cloudroot crop's distinct sunlight range"
	)
	var planted: Dictionary = _farming.plant_selected_crop(plot.plot_id)
	_check(
		(
			bool(planted.get("ok", false))
			and plot.crop_id == CLOUDROOT_ID
			and _player.inventory.get_item_count(&"solarworld.seed.cloudroot") == 3
		),
		"Cloudroot plants only in its compatible soil and local environment"
	)
	if not bool(planted.get("ok", false)):
		return plot
	var water_before: int = _player.inventory.get_item_count(WATER_ID)
	var watered: Dictionary = _farming.water_target_plot(plot.plot_id)
	_check(
		(
			bool(watered.get("ok", false))
			and _player.inventory.get_item_count(WATER_ID) == water_before - 1
		),
		"the second crop consumes its own water unit from the real flask stack"
	)
	var low_health_conditions: Dictionary = conditions.duplicate(true)
	low_health_conditions["sunlight"] = 0.9
	var health_before_stress: float = plot.health
	plot.advance_time(10.0, low_health_conditions)
	_check(plot.health < health_before_stress, "out-of-range sunlight damages the planted crop")
	plot.health = 10.0
	var severely_stressed_health: float = plot.health
	plot.advance_time(10.0, conditions)
	_check(
		plot.health > 10.0 and plot.growth_progress == 0.0,
		"a severely stressed crop can recover before growth resumes"
	)
	plot.advance_time(100.0, conditions)
	_check(
		plot.growth_progress > 0.0 and plot.health > severely_stressed_health,
		"compatible shade and moisture restart growth and restore condition"
	)
	return plot


func _test_harvest_capacity(plot: FarmPlot) -> void:
	if not is_instance_valid(plot):
		_check(false, "Sunbean plot remains available for harvest")
		return
	await _move_player_to_plot(plot)
	var harvest: Dictionary = plot.execute_interaction(_player)
	_check(
		bool(harvest.get("ok", false)) and plot.crop_id == &"" and plot.was_harvested,
		"mature crop interaction harvests once and returns prepared soil"
	)
	var pickup: ResourcePickup
	for candidate in _island.get_resource_pickups():
		if candidate.item_id == POD_ID:
			pickup = candidate
			break
	_check(
		pickup != null and pickup.quantity == 3,
		"crop yield becomes a stable world pickup instead of disappearing into a full pack"
	)
	if pickup == null:
		return
	var actor := Node3D.new()
	actor.name = "FarmCapacityActor"
	var inventory := INVENTORY_SYSTEM_SCRIPT.new() as InventorySystem
	inventory.name = "Inventory"
	inventory.owner_id = &"player.m5.farm-capacity"
	inventory.starting_slots = 1
	inventory.definition_paths = PackedStringArray(
		[
			"res://data/items/sunbean_pod.tres",
			"res://data/items/plant_fiber.tres",
			"res://data/items/sunspore_truffle.tres",
		]
	)
	actor.add_child(inventory)
	_game.add_child(actor)
	actor.global_position = pickup.global_position + Vector3(0.0, 0.0, 1.0)
	inventory.add_item(POD_ID, 19)
	var partial: Dictionary = pickup.execute_interaction(actor)
	_check(
		(
			bool(partial.get("ok", false))
			and int(partial.get("added", 0)) == 1
			and int(partial.get("remaining", 0)) == 2
			and pickup.quantity == 2
		),
		"partial harvest-pickup capacity transfers only accepted items and preserves the remainder"
	)
	inventory.remove_item(POD_ID, 20)
	var remainder: Dictionary = pickup.execute_interaction(actor)
	_check(
		(
			bool(remainder.get("ok", false))
			and int(remainder.get("added", 0)) == 2
			and _island.get_resource_pickups().is_empty()
		),
		"remaining crop produce is conserved and collectable after capacity becomes available"
	)
	actor.queue_free()


func _test_animal_behaviour_and_invitation() -> void:
	var animal: FarmAnimal = _farm_runtime.get_animals()[0]
	var player_local: Vector3 = animal.position + Vector3(1.5, 0.12, 0.0)
	_player.global_position = _island.to_global(player_local)
	_player.velocity = Vector3.ZERO
	var hunger_before: float = animal.hunger
	animal.simulate(60.0, _player.global_position)
	_check(animal.hunger < hunger_before, "animal hunger need changes with elapsed simulation time")
	var movement_before: Vector3 = animal.position
	animal.wander_elapsed = 5.0
	animal.simulate(1.0, _player.global_position)
	_check(
		animal.position.distance_to(movement_before) > 0.0 or animal.movement_state == &"wandering",
		"nearby animal chooses a safe deterministic wander target and changes movement state"
	)
	var discovery_before_feed: bool = animal.force_resource_discovery()
	_check(
		not discovery_before_feed,
		"resource discovery is locked until the animal is trusted and healthy"
	)
	animal.hunger = 50.0
	animal.condition = 50.0
	animal.trust = 0.0
	var meals_before: int = _player.inventory.get_item_count(MEAL_ID)
	var fed: Dictionary = animal.execute_interaction(_player)
	_check(
		(
			bool(fed.get("ok", false))
			and animal.hunger > 50.0
			and animal.condition > 50.0
			and animal.trust >= 20.0
			and _player.inventory.get_item_count(MEAL_ID) == meals_before - 1
		),
		"feeding consumes a real meal and improves animal hunger, condition, and trust"
	)
	var discovery_before: int = animal.discovery_count
	animal.simulate(animal.definition.forage_interval_seconds, _player.global_position)
	_check(
		(
			animal.pending_resource_quantity == animal.definition.foraged_quantity
			and animal.discovery_count == discovery_before + 1
		),
		"trusted, healthy Mossback behavior discovers its original sunspore truffle resource"
	)
	_player.global_position = animal.global_position + Vector3(1.5, 0.0, 0.0)
	var truffles_before: int = _player.inventory.get_item_count(TRUFFLE_ID)
	var collected: Dictionary = animal.execute_interaction(_player)
	_check(
		(
			bool(collected.get("ok", false))
			and animal.pending_resource_quantity == 0
			and _player.inventory.get_item_count(TRUFFLE_ID) == truffles_before + 1
		),
		"animal resource collection transfers the discovered output into real inventory"
	)
	_check(
		animal.collected_resource_count == 1 and animal.last_interaction == &"collected",
		"animal collection updates persistent discovery and interaction state"
	)
	var final_position: Vector2 = Vector2(animal.position.x, animal.position.z)
	_check(
		(
			_farm_runtime.is_animal_position_valid(final_position, animal.animal_id)
			and (
				absf(
					(
						animal.position.y
						- _island.get_surface_height(final_position.x, final_position.y)
					)
				)
				<= 0.2
			)
		),
		"animal stable local position remains on safe island ground"
	)
	_check(
		(
			_animals
			. place_animal(
				animal.animal_id, Vector3(-9.0, _island.get_surface_height(-9.0, -2.0), -2.0)
			)
			. get("ok", false)
		),
		"reusable animal placement accepts validated island ground"
	)
	_check(
		not bool(
			_animals.place_animal(animal.animal_id, Vector3(50.0, 0.0, 50.0)).get("ok", false)
		),
		"animal placement rejects out-of-bounds positions"
	)
	_player.global_position = _island.to_global(
		Vector3(-8.0, _island.get_surface_height(-8.0, -2.0) + 0.12, -2.0)
	)
	_player.inventory.add_item(FIBER_ID, 2)
	_player.inventory.add_item(MEAL_ID, 1)
	var fiber_before: int = _player.inventory.get_item_count(FIBER_ID)
	var invitation: Dictionary = _animals.invite_near_player(SPECIES_ID)
	_check(
		(
			bool(invitation.get("ok", false))
			and _farm_runtime.get_animals().size() == 2
			and _player.inventory.get_item_count(FIBER_ID) == fiber_before - 2
		),
		"animal invitation charges its actual fiber and meal costs before adding a stable animal"
	)
	var full_actor := Node3D.new()
	full_actor.name = "AnimalCapacityActor"
	var full_inventory := INVENTORY_SYSTEM_SCRIPT.new() as InventorySystem
	full_inventory.name = "Inventory"
	full_inventory.owner_id = &"player.m5.animal-capacity"
	full_inventory.starting_slots = 1
	full_inventory.definition_paths = PackedStringArray(
		[
			"res://data/items/plant_fiber.tres",
			"res://data/items/sunspore_truffle.tres",
		]
	)
	full_actor.add_child(full_inventory)
	_game.add_child(full_actor)
	full_actor.global_position = animal.global_position + Vector3(1.0, 0.0, 0.0)
	full_inventory.add_item(FIBER_ID, 99)
	_check(animal.force_resource_discovery(), "animal can discover a second resource after care")
	var pending_before: int = animal.pending_resource_quantity
	var blocked: Dictionary = animal.execute_interaction(full_actor)
	_check(
		not bool(blocked.get("ok", false)) and animal.pending_resource_quantity == pending_before,
		"a full inventory leaves the discovered animal resource available"
	)
	full_inventory.remove_item(FIBER_ID, 99)
	var accepted: Dictionary = animal.execute_interaction(full_actor)
	_check(
		(
			bool(accepted.get("ok", false))
			and full_inventory.get_item_count(TRUFFLE_ID) == 1
			and animal.pending_resource_quantity == 0
		),
		"animal discovery persists until inventory capacity is available"
	)
	full_actor.queue_free()


func _test_farm_crafting_and_storage() -> void:
	_player.inventory.add_item(POD_ID, 1)
	_player.inventory.add_item(FIBER_ID, 1)
	var craft_started: Dictionary = _crafting.begin_craft(
		MEAL_RECIPE_ID, _player.inventory, &"hand"
	)
	var crafted: Dictionary = _crafting.confirm_pending_craft(&"hand")
	_check(
		(
			bool(craft_started.get("ok", false))
			and bool(crafted.get("ok", false))
			and _player.inventory.get_item_count(MEAL_ID) >= 1
		),
		"harvested Sunbean and gathered fiber craft a reusable animal-feed meal"
	)
	var storage: FarmStorageContainer = _farm_runtime.get_farm_storage()
	_check(storage != null, "the island owns a reusable farming basket with its own inventory")
	if storage == null:
		return
	_player.global_position = _island.to_global(
		Vector3(4.0, _island.get_surface_height(4.0, 2.5) + 0.12, 2.5)
	)
	var before_deposit: int = _player.inventory.get_item_count(WATER_ID)
	var deposited: Dictionary = _farming.deposit_farm_items()
	_check(
		(
			bool(deposited.get("ok", false))
			and int(deposited.get("transferred", 0)) > 0
			and storage.inventory.get_item_count(WATER_ID) == before_deposit
		),
		"farm materials and supplies transfer into physical storage without duplication"
	)
	var stored_total: int = 0
	for stack in storage.inventory.get_all_slots():
		if not stack.is_empty():
			stored_total += int(stack["quantity"])
	var withdrawn: Dictionary = _farming.withdraw_farm_items()
	_check(
		(
			bool(withdrawn.get("ok", false))
			and _farming._storage_item_count() == 0
			and _player.inventory.get_item_count(WATER_ID) == before_deposit
		),
		"farm supplies can be moved back from storage using atomic partial-safe transfers"
	)
	_check(stored_total > 0, "storage save data contains actual farming inventory stacks")


func _test_save_load_and_legacy_compatibility() -> void:
	var saved_world: Dictionary = _world_manager.serialize_state()
	var saved_inventory: Dictionary = _player.inventory.serialize_state()
	var saved_runtime: Dictionary = saved_world["active_island"]["runtime_state"]
	_check(
		(
			_island.can_restore_runtime_state(saved_runtime)
			and saved_runtime.get("farm_plots", []).size() == 2
			and saved_runtime.get("animals", []).size() == 2
		),
		"M5 runtime serializer validates crop plots, animal behaviours, cistern, and farm storage"
	)
	var saved_plot_id: String = str(saved_runtime["farm_plots"][1]["plot_id"])
	var saved_growth: float = float(saved_runtime["farm_plots"][1]["growth_progress"])
	var saved_animal_id: String = str(saved_runtime["animals"][0]["animal_id"])
	var saved_hunger: float = float(saved_runtime["animals"][0]["hunger"])
	var save_result: Dictionary = _save_manager.call(
		"save_slot", 1, {"schema": 3, "world": saved_world, "inventory": saved_inventory}
	)
	var load_result: Dictionary = _save_manager.call("load_slot", 1)
	_check(
		(
			bool(save_result.get("ok", false))
			and int(save_result.get("version", -1)) == 1
			and bool(load_result.get("ok", false))
		),
		"M5 snapshot round-trips through the existing SaveManager envelope version 1"
	)
	var changed_plot: FarmPlot = _farm_runtime.get_farm_plot(StringName(saved_plot_id))
	var changed_animal: FarmAnimal = _farm_runtime.get_animal(StringName(saved_animal_id))
	if changed_plot != null:
		changed_plot.growth_progress = 0.0
	if changed_animal != null:
		changed_animal.hunger = 0.0
	_farm_runtime.get_raincatch_cistern().water_units = 0
	var loaded_data: Dictionary = load_result.get("data", {})
	var loaded_world: Variant = loaded_data.get("world", {})
	var loaded_inventory: Variant = loaded_data.get("inventory", {})
	var world_restored: bool = (
		loaded_world is Dictionary and _world_manager.restore_state(loaded_world)
	)
	var inventory_restored: Dictionary = _player.inventory.restore_state(loaded_inventory)
	var restored_plot: FarmPlot = _farm_runtime.get_farm_plot(StringName(saved_plot_id))
	var restored_animal: FarmAnimal = _farm_runtime.get_animal(StringName(saved_animal_id))
	_check(
		(
			world_restored
			and restored_plot != null
			and is_equal_approx(restored_plot.growth_progress, saved_growth)
		),
		"save/load restores planted crop growth and stable farm-plot identity"
	)
	_check(
		(
			world_restored
			and restored_animal != null
			and is_equal_approx(restored_animal.hunger, saved_hunger)
		),
		"save/load restores animal needs and stable animal identity"
	)
	_check(
		(
			world_restored
			and (
				_farm_runtime.get_raincatch_cistern().water_units
				== int(saved_runtime["raincatch"]["water_units"])
			)
		),
		"save/load restores finite raincatch storage and regeneration state"
	)
	_check(
		(
			bool(inventory_restored.get("ok", false))
			and (
				_player.inventory.get_item_count(WATER_ID)
				== saved_inventory.get("slots", []).reduce(_count_item.bind(WATER_ID), 0)
			)
		),
		"player inventory restores alongside the unchanged world-save envelope"
	)
	var restored_storage: Dictionary = _farm_runtime.get_farm_storage().serialize_state()
	_check(
		(
			restored_storage["inventory"]["slots"]
			== saved_runtime["farm_storage"]["inventory"]["slots"]
		),
		"save/load restores the farm basket's actual stored stacks"
	)

	var m4_runtime: Dictionary = saved_runtime.duplicate(true)
	for key in [
		"farm_plots",
		"next_farm_plot_ordinal",
		"animals",
		"next_animal_ordinal",
		"m5_starter_pack_granted",
		"raincatch",
		"farm_storage",
	]:
		m4_runtime.erase(key)
	var m4_world: Dictionary = saved_world.duplicate(true)
	m4_world["active_island"]["runtime_state"] = m4_runtime
	_check(
		_world_manager.can_restore_state(m4_world),
		"M4 world fixture with resources, pickups, and structures remains compatible"
	)
	var m3_runtime: Dictionary = m4_runtime.duplicate(true)
	m3_runtime.erase("structures")
	m3_runtime.erase("next_structure_ordinal")
	var m3_world: Dictionary = saved_world.duplicate(true)
	m3_world["active_island"]["runtime_state"] = m3_runtime
	_check(
		_world_manager.can_restore_state(m3_world),
		"M3 world fixture with resources and pickups remains compatible"
	)
	var m2_world: Dictionary = {
		"schema_version": 1,
		"active_island_id": str(_island.definition.island_id),
		"discovered_island_ids": [str(_island.definition.island_id)],
	}
	_check(
		_world_manager.can_restore_state(m2_world),
		"M2 identity-only world fixture remains compatible"
	)
	_check(
		(
			_world_manager.restore_state(m4_world)
			and _farm_runtime.get_farm_plots().is_empty()
			and _farm_runtime.get_animals().size() == 1
		),
		"M4 restore defaults only M5 farm state while preserving legacy structures and authored animals"
	)
	_check(
		(
			_world_manager.restore_state(m3_world)
			and _farm_runtime.get_farm_plots().is_empty()
			and _farm_runtime.get_animals().size() == 1
		),
		"M3 restore supplies safe M5 defaults without changing its saved payload"
	)
	_check(
		(
			_world_manager.restore_state(m2_world)
			and _farm_runtime.get_farm_plots().is_empty()
			and _farm_runtime.get_animals().size() == 1
		),
		"M2 restore clears later runtime state and respawns authored defaults"
	)
	_check(
		int(_save_manager.get("SAVE_VERSION")) == 1,
		"M5 keeps the SaveManager envelope version unchanged"
	)
	_check(
		(
			_world_manager.restore_state(saved_world)
			and _player.inventory.restore_state(saved_inventory).get("ok", false)
		),
		"current M5 runtime can be restored after all legacy compatibility checks"
	)


func _test_malformed_runtime_data() -> void:
	var before: Dictionary = _island.serialize_runtime_state()
	var malformed_plot: Dictionary = before.duplicate(true)
	var plots: Array = malformed_plot["farm_plots"]
	var plot_state: Dictionary = plots[0].duplicate(true)
	plot_state["soil_id"] = "solarworld.soil.unknown"
	plots[0] = plot_state
	malformed_plot["farm_plots"] = plots
	_check(
		(
			not _island.can_restore_runtime_state(malformed_plot)
			and _island.serialize_runtime_state() == before
		),
		"malformed or unknown soil data fails restore preflight without mutation"
	)
	var malformed_animal: Dictionary = before.duplicate(true)
	var animals: Array = malformed_animal["animals"]
	var animal_state: Dictionary = animals[0].duplicate(true)
	animal_state["condition"] = 101.0
	animals[0] = animal_state
	malformed_animal["animals"] = animals
	_check(
		(
			not _island.can_restore_runtime_state(malformed_animal)
			and _island.serialize_runtime_state() == before
		),
		"animal restore rejects out-of-range condition values atomically"
	)
	var malformed_cistern: Dictionary = before.duplicate(true)
	var cistern: Dictionary = malformed_cistern["raincatch"].duplicate(true)
	cistern["water_units"] = 999
	malformed_cistern["raincatch"] = cistern
	_check(
		not _island.can_restore_runtime_state(malformed_cistern),
		"cistern restore rejects water outside its finite capacity"
	)
	var malformed_storage: Dictionary = before.duplicate(true)
	var storage: Dictionary = malformed_storage["farm_storage"].duplicate(true)
	var stored_inventory: Dictionary = storage["inventory"].duplicate(true)
	stored_inventory["slot_capacity"] = 999
	storage["inventory"] = stored_inventory
	malformed_storage["farm_storage"] = storage
	_check(
		not _island.can_restore_runtime_state(malformed_storage),
		"farm-storage restore rejects malformed inventory capacity"
	)
	var malformed_world: Dictionary = _world_manager.serialize_state()
	var descriptor: Dictionary = malformed_world["active_island"]
	descriptor["runtime_state"] = malformed_animal
	malformed_world["active_island"] = descriptor
	_check(
		(
			not _world_manager.can_restore_state(malformed_world)
			and _island.serialize_runtime_state() == before
		),
		"WorldManager rejects malformed M5 data before changing the live island"
	)


func _move_player_to_plot(plot: FarmPlot) -> bool:
	if not is_instance_valid(plot):
		return false
	var local_position: Vector3 = plot.position + Vector3(0.0, 0.12, 1.8)
	local_position.y = _island.get_surface_height(local_position.x, local_position.z) + 0.12
	_player.global_position = _island.to_global(local_position)
	_player.velocity = Vector3.ZERO
	await _wait_physics_frames(2)
	if not is_instance_valid(plot):
		return false
	return _player.global_position.distance_to(plot.global_position) <= 4.0


func _new_inventory_actor(
	actor_name: String, owner_id: StringName, slot_count: int, paths: PackedStringArray
) -> Node3D:
	var actor := Node3D.new()
	actor.name = actor_name
	var inventory := INVENTORY_SYSTEM_SCRIPT.new() as InventorySystem
	inventory.name = "Inventory"
	inventory.owner_id = owner_id
	inventory.starting_slots = slot_count
	inventory.definition_paths = paths
	actor.add_child(inventory)
	_game.add_child(actor)
	return actor


func _count_item(total: int, stack: Dictionary, item_id: StringName) -> int:
	if not stack.is_empty() and StringName(str(stack.get("item_id", ""))) == item_id:
		return total + int(stack.get("quantity", 0))
	return total


func _wait_physics_frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
		return
	_failures += 1
	push_error("FAIL: " + description)
