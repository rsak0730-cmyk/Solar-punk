extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player_rig.tscn")
const FOUNDATION_HUD_SCRIPT: Script = preload("res://scripts/ui/foundation_hud.gd")
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/saving/save_manager.gd")
const INVENTORY_SYSTEM_SCRIPT: Script = preload("res://scripts/inventory/inventory_system.gd")
const BUILDING_DEFINITION_SCRIPT: Script = preload("res://scripts/building/building_definition.gd")
const BUILDING_CATALOG_SCRIPT: Script = preload("res://scripts/building/building_catalog.gd")
const RECIPE_DEFINITION_SCRIPT: Script = preload("res://scripts/crafting/recipe_definition.gd")
const RECIPE_CATALOG_SCRIPT: Script = preload("res://scripts/crafting/recipe_catalog.gd")
const CONSTRUCTION_SYSTEM_SCRIPT: Script = preload("res://scripts/building/construction_system.gd")
const CRAFTING_SYSTEM_SCRIPT: Script = preload("res://scripts/crafting/crafting_system.gd")

const FIBER_ID: StringName = &"solarworld.material.plant_fiber"
const WOOD_ID: StringName = &"solarworld.material.wood"
const STONE_ID: StringName = &"solarworld.material.stone"
const CORD_ID: StringName = &"solarworld.material.fiber_cord"
const PLANK_ID: StringName = &"solarworld.material.timber_plank"
const WORKBENCH_BUILDING_ID: StringName = &"solarworld.building.field_workbench"
const PLATFORM_BUILDING_ID: StringName = &"solarworld.building.timber_platform"
const SCREEN_BUILDING_ID: StringName = &"solarworld.building.reed_screen"
const HAND_CORD_RECIPE_ID: StringName = &"solarworld.recipe.fiber_cord"
const WORKBENCH_PLANK_RECIPE_ID: StringName = &"solarworld.recipe.timber_plank"
const WORKBENCH_STATION_ID: StringName = &"solarworld.station.field_workbench"
const SMART_WORKBENCH_STATION_ID: StringName = &"solarworld.station.smart_workbench"
const SMART_WORKBENCH_RECIPE_ID: StringName = &"solarworld.recipe.conductive_coil"
const CONDUCTIVE_COIL_ID: StringName = &"solarworld.material.conductive_coil"
var _smart_workbench_power_available: bool = false
var _all_item_paths: PackedStringArray = PackedStringArray(
	[
		"res://data/items/plant_fiber.tres",
		"res://data/items/wood.tres",
		"res://data/items/stone.tres",
		"res://data/items/fiber_cord.tres",
		"res://data/items/timber_plank.tres",
		"res://data/items/conductive_coil.tres",
	]
)

var _failures: int = 0
var _game: Node3D
var _world_manager: WorldManager
var _player: PlayerController
var _island: IslandScene
var _hud: FoundationHUD
var _construction: ConstructionSystem
var _crafting: CraftingSystem
var _save_manager: Node
var _requested_station_id: StringName = &""


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_definition_validation()
	_game = Node3D.new()
	_game.name = "BuildingCraftingTestRoot"
	root.add_child(_game)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_game.add_child(_world_manager)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_game.add_child(_player)
	_hud = FOUNDATION_HUD_SCRIPT.new() as FoundationHUD
	_game.add_child(_hud)
	_save_manager = SAVE_MANAGER_SCRIPT.new()
	_save_manager.set("storage_root", "user://solarworld_m4_build_craft_%d" % Time.get_ticks_usec())
	_save_manager.call("set_active_slot", 1)
	_save_manager.call("set_autosave_enabled", false)
	root.add_child(_save_manager)
	await process_frame
	await physics_frame
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(8)
	_island = _world_manager.get_active_island()
	_crafting = CRAFTING_SYSTEM_SCRIPT.new() as CraftingSystem
	_crafting.name = "CraftingSystemTest"
	_game.add_child(_crafting)
	_crafting.set_station_power_check(Callable(self, "_is_smart_workbench_powered"))
	_construction = CONSTRUCTION_SYSTEM_SCRIPT.new() as ConstructionSystem
	_construction.name = "ConstructionSystemTest"
	_game.add_child(_construction)
	_construction.configure(_player, _world_manager)
	_construction.set_process(false)
	_connect_test_ui()
	await process_frame
	_test_inventory_transactions_and_crafting()
	_test_powered_recipe_gating()
	await _test_invalid_placement()
	await _test_valid_construction_and_workstation()
	await _test_structure_persistence_and_legacy_fixtures()
	_test_refunds_and_capacity_failure()
	if _failures == 0:
		print("Building, Construction, Crafting, and Persistence tests passed.")
	else:
		push_error("Building and Crafting tests failed: %d" % _failures)
	_game.queue_free()
	_save_manager.queue_free()
	quit(_failures)


func _record_craft_station_request(station_id: StringName) -> void:
	_requested_station_id = station_id


func _connect_test_ui() -> void:
	_hud.set_available_buildings(_construction.get_buildings())
	_construction.build_mode_changed.connect(_hud.show_build_panel)
	_construction.construction_state_changed.connect(_hud.update_construction_state)
	_construction.action_completed.connect(_hud.show_feedback)
	_hud.building_selected.connect(_construction.select_building)
	_hud.placement_mode_selected.connect(_construction.set_placement_mode)
	_hud.rotate_requested.connect(_construction.rotate_selected)
	_hud.placement_confirm_requested.connect(_construction.confirm_placement)
	_hud.dismantle_mode_toggled.connect(_construction.set_dismantle_mode)
	_hud.dismantle_confirm_requested.connect(_construction.confirm_dismantle)
	_hud.build_cancel_requested.connect(_construction.cancel_build_mode)
	_hud.craft_station_requested.connect(_record_craft_station_request)


func _test_definition_validation() -> void:
	var catalog := BUILDING_CATALOG_SCRIPT.new() as BuildingCatalog
	_check(
		catalog.load_default_definitions(), "original modular-piece definitions validate and load"
	)
	_check(
		catalog.size() == 13,
		(
			"the construction catalogue includes four M4 pieces and five M6 energy structures, "
			+ "plus four M7 automation structures"
		)
	)
	var solar_definition: BuildingDefinition = catalog.get_definition(
		EnergyContract.SOLAR_PANEL_BUILDING_ID
	)
	var malformed_solar: BuildingDefinition
	if solar_definition != null:
		malformed_solar = solar_definition.duplicate(true) as BuildingDefinition
		malformed_solar.rated_output_kw = 0.0
	_check(
		(
			solar_definition != null
			and solar_definition.is_valid()
			and is_instance_valid(malformed_solar)
			and not malformed_solar.is_valid()
		),
		"renewable building definitions validate real generator ratings and reject inert panels"
	)
	var workbench: BuildingDefinition = (
		load("res://data/buildings/field_workbench.tres") as BuildingDefinition
	)
	var duplicate: BuildingDefinition = workbench.duplicate(true) as BuildingDefinition
	_check(
		catalog.register_definition(duplicate) == false,
		"building catalog rejects duplicate stable IDs"
	)
	var malformed := BUILDING_DEFINITION_SCRIPT.new() as BuildingDefinition
	malformed.building_id = &"solarworld.building.malformed"
	malformed.display_name = "Malformed"
	malformed.visual_kind = &"platform"
	malformed.costs = []
	_check(not malformed.is_valid(), "building definitions reject missing or malformed costs")
	_check(
		not catalog.register_definition(malformed),
		"building catalog refuses malformed definitions without registering them"
	)
	var duplicate_set := BUILDING_CATALOG_SCRIPT.new() as BuildingCatalog
	_check(
		not duplicate_set.load_definitions([workbench, duplicate]),
		"bulk building catalog load rejects duplicate definitions atomically"
	)
	var bad_cost_definition: BuildingDefinition = workbench.duplicate(true) as BuildingDefinition
	bad_cost_definition.building_id = &"solarworld.building.bad_cost"
	bad_cost_definition.costs = [
		{"item_id": WOOD_ID, "quantity": 2}, {"item_id": WOOD_ID, "quantity": 1}
	]
	_check(
		not bad_cost_definition.is_valid(), "building definitions reject duplicated ingredient rows"
	)

	var recipe_catalog := RECIPE_CATALOG_SCRIPT.new() as RecipeCatalog
	_check(
		recipe_catalog.load_default_recipes(), "data-driven recipe definitions load and validate"
	)
	var cord_recipe: RecipeDefinition = (
		load("res://data/recipes/fiber_cord.tres") as RecipeDefinition
	)
	var recipe_duplicate: RecipeDefinition = cord_recipe.duplicate(true) as RecipeDefinition
	_check(
		not recipe_catalog.register_recipe(recipe_duplicate),
		"recipe catalog rejects duplicate stable recipe IDs"
	)
	var powered_recipe: RecipeDefinition = recipe_catalog.get_recipe(SMART_WORKBENCH_RECIPE_ID)
	_check(
		(
			powered_recipe != null
			and powered_recipe.is_valid()
			and powered_recipe.requires_power
			and powered_recipe.workstation_id == SMART_WORKBENCH_STATION_ID
		),
		"Conductive Coil recipe is registered as a genuinely powered Smart Workbench recipe"
	)
	var malformed_recipe: RecipeDefinition = cord_recipe.duplicate(true) as RecipeDefinition
	malformed_recipe.recipe_id = &"solarworld.recipe.malformed"
	malformed_recipe.ingredients = [
		{"item_id": FIBER_ID, "quantity": 1}, {"item_id": FIBER_ID, "quantity": 2}
	]
	_check(
		not malformed_recipe.is_valid(),
		"recipe validation rejects duplicate or malformed ingredients"
	)


func _test_inventory_transactions_and_crafting() -> void:
	var inventory: InventorySystem = _player.inventory
	inventory.add_item(FIBER_ID, 6)
	inventory.add_item(WOOD_ID, 12)
	inventory.add_item(STONE_ID, 4)
	var before_failed_transaction: Dictionary = inventory.serialize_state()
	var insufficient_costs: Dictionary = inventory.transact(
		[{"item_id": WOOD_ID, "quantity": 13}], [{"item_id": PLANK_ID, "quantity": 1}]
	)
	_check(
		not bool(insufficient_costs.get("ok", false)),
		"multi-item transaction rejects insufficient input"
	)
	_check(
		inventory.serialize_state() == before_failed_transaction,
		"failed ingredient transaction changes no stack or revision"
	)
	var malformed_transaction: Dictionary = inventory.transact(
		[{"item_id": WOOD_ID, "quantity": 1, "unexpected": true}], [], true
	)
	_check(
		not bool(malformed_transaction.get("ok", false)),
		"malformed transaction entries are rejected"
	)

	var wrong_station: Dictionary = _crafting.begin_craft(
		WORKBENCH_PLANK_RECIPE_ID, inventory, &"hand"
	)
	_check(
		not bool(wrong_station.get("ok", false)),
		"workbench recipe is unavailable without its station"
	)
	var before_cancel: Dictionary = inventory.serialize_state()
	var selected: Dictionary = _crafting.begin_craft(HAND_CORD_RECIPE_ID, inventory, &"hand")
	_check(bool(selected.get("ok", false)), "hand recipe enters a cancellable confirmation state")
	var cancelled: Dictionary = _crafting.cancel_pending_craft()
	_check(
		bool(cancelled.get("cancelled", false)),
		"selected recipe can be cancelled before confirmation"
	)
	_check(
		inventory.serialize_state() == before_cancel,
		"recipe cancellation consumes no ingredients and adds no output"
	)
	selected = _crafting.begin_craft(HAND_CORD_RECIPE_ID, inventory, &"hand")
	var crafted: Dictionary = _crafting.confirm_pending_craft(&"hand")
	_check(
		(
			bool(selected.get("ok", false))
			and bool(crafted.get("ok", false))
			and inventory.get_item_count(FIBER_ID) == 4
			and inventory.get_item_count(CORD_ID) == 1
		),
		"confirmed hand recipe atomically consumes fiber and creates one cord"
	)

	var empty_inventory: InventorySystem = _new_inventory(&"player.m4.insufficient", 3)
	var empty_before: Dictionary = empty_inventory.serialize_state()
	var insufficient_recipe: Dictionary = _crafting.begin_craft(
		WORKBENCH_PLANK_RECIPE_ID, empty_inventory, WORKBENCH_STATION_ID
	)
	_check(
		(
			not bool(insufficient_recipe.get("ok", false))
			and empty_inventory.serialize_state() == empty_before
		),
		"crafting rejects insufficient ingredients without mutating an empty inventory"
	)

	var full_output_inventory: InventorySystem = _new_inventory(&"player.m4.full-output", 2)
	full_output_inventory.add_item(WOOD_ID, 3)
	full_output_inventory.add_item(STONE_ID, 1)
	var full_before: Dictionary = full_output_inventory.serialize_state()
	var full_output: Dictionary = _crafting.begin_craft(
		WORKBENCH_PLANK_RECIPE_ID, full_output_inventory, WORKBENCH_STATION_ID
	)
	_check(
		(
			not bool(full_output.get("ok", false))
			and full_output_inventory.serialize_state() == full_before
		),
		"full inventory output-capacity check fails before consuming recipe inputs"
	)

	var partial_inventory: InventorySystem = _new_inventory(&"player.m4.partial-output", 2)
	partial_inventory.add_item(CORD_ID, 98)
	partial_inventory.add_item(FIBER_ID, 2)
	var partial_start: Dictionary = _crafting.begin_craft(
		HAND_CORD_RECIPE_ID, partial_inventory, &"hand"
	)
	var partial_craft: Dictionary = _crafting.confirm_pending_craft(&"hand")
	_check(
		(
			bool(partial_start.get("ok", false))
			and bool(partial_craft.get("ok", false))
			and partial_inventory.get_item_count(CORD_ID) == 99
			and partial_inventory.get_item_count(FIBER_ID) == 0
		),
		"crafted output fills an available partial stack without consuming an extra slot"
	)
	_check(
		(
			_crafting.get_available_recipes(&"hand").size() == 2
			and _crafting.get_available_recipes(WORKBENCH_STATION_ID).size() == 3
			and _crafting.get_available_recipes(SMART_WORKBENCH_STATION_ID).size() == 3
		),
		"recipe list is filtered by hand and matching workbench capabilities"
	)
	_check(
		_hud._craft_panel != null and not _hud._craft_panel.visible,
		"crafting panel is constructed and starts closed"
	)
	_hud.show_crafting_panel(&"hand", _crafting.get_available_recipes(&"hand"))
	_check(
		_hud._craft_panel.visible and _hud._recipe_list.get_child_count() == 2,
		"touch-friendly crafting UI lists the actual hand recipes"
	)
	_hud.hide_crafting_panel()


func _is_smart_workbench_powered(station_id: StringName) -> bool:
	return station_id == SMART_WORKBENCH_STATION_ID and _smart_workbench_power_available


func _test_powered_recipe_gating() -> void:
	var inventory: InventorySystem = _new_inventory(&"player.m6.smart-workbench", 6)
	inventory.add_item(CORD_ID, 2)
	inventory.add_item(STONE_ID, 1)
	var before_unpowered: Dictionary = inventory.serialize_state()
	var unpowered_start: Dictionary = _crafting.begin_craft(
		SMART_WORKBENCH_RECIPE_ID, inventory, SMART_WORKBENCH_STATION_ID
	)
	_check(
		(
			not bool(unpowered_start.get("ok", false))
			and inventory.serialize_state() == before_unpowered
		),
		"an unpowered Smart Workbench rejects its recipe without reserving ingredients"
	)
	_smart_workbench_power_available = true
	var selected: Dictionary = _crafting.begin_craft(
		SMART_WORKBENCH_RECIPE_ID, inventory, SMART_WORKBENCH_STATION_ID
	)
	var before_lost_power: Dictionary = inventory.serialize_state()
	_smart_workbench_power_available = false
	var power_lost: Dictionary = _crafting.confirm_pending_craft(SMART_WORKBENCH_STATION_ID)
	_check(
		(
			bool(selected.get("ok", false))
			and not bool(power_lost.get("ok", false))
			and inventory.serialize_state() == before_lost_power
		),
		"losing Smart Workbench power before confirmation consumes no ingredients or output"
	)
	_crafting.cancel_pending_craft()
	_smart_workbench_power_available = true
	selected = _crafting.begin_craft(
		SMART_WORKBENCH_RECIPE_ID, inventory, SMART_WORKBENCH_STATION_ID
	)
	var crafted: Dictionary = _crafting.confirm_pending_craft(SMART_WORKBENCH_STATION_ID)
	_check(
		(
			bool(selected.get("ok", false))
			and bool(crafted.get("ok", false))
			and inventory.get_item_count(CORD_ID) == 0
			and inventory.get_item_count(STONE_ID) == 0
			and inventory.get_item_count(CONDUCTIVE_COIL_ID) == 1
		),
		"a powered Smart Workbench atomically crafts one registered Conductive Coil"
	)
	_smart_workbench_power_available = false


func _test_invalid_placement() -> void:
	_construction.open_build_mode()
	_hud.show_build_panel(true)
	var workbench_button: Button = _find_building_button("Field Workbench")
	_check(workbench_button != null, "build panel lists the real workstation definition")
	if workbench_button != null:
		workbench_button.pressed.emit()
	_check(
		_construction.selected_building_id == WORKBENCH_BUILDING_ID,
		"selecting a build-list row selects that data-driven piece"
	)
	var authored_animals: Array[FarmAnimal] = _island.get_farm_runtime().get_animals()
	if not authored_animals.is_empty():
		var animal: FarmAnimal = authored_animals[0]
		var original_player_position: Vector3 = _player.global_position
		_player.global_position = animal.global_position + Vector3(2.0, 0.0, 0.0)
		var animal_overlap: Dictionary = _construction.preview_at_world_position(
			animal.global_position
		)
		_check(
			(
				not bool(animal_overlap.get("ok", false))
				and str(animal_overlap.get("error", "")).contains("farm plots, animals")
			),
			"construction preview rejects footprints that overlap a living farm animal"
		)
		_player.global_position = original_player_position
	var before: Dictionary = _player.inventory.serialize_state()
	var out_of_bounds: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 20.0, 15.0)
	)
	_check(
		not bool(out_of_bounds.get("ok", false)),
		"placement outside the authored island is rejected"
	)
	var too_far: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 0.0, -9.0)
	)
	_check(
		(
			not bool(too_far.get("ok", false))
			and str(too_far.get("error", "")).contains("build distance")
		),
		"placement beyond the player distance limit is rejected"
	)
	var obstacle := StaticBody3D.new()
	obstacle.name = "PlacementCollisionFixture"
	obstacle.collision_layer = 1
	obstacle.collision_mask = 0
	var obstacle_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.3, 0.7)
	obstacle_shape.shape = box
	obstacle.position = Vector3(0.0, _island.get_surface_height(0.0, 4.0) + 0.22, 4.0)
	obstacle.add_child(obstacle_shape)
	_island.add_child(obstacle)
	await _wait_physics_frames(2)
	var collision: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 0.0, 4.0)
	)
	_check(
		(
			not bool(collision.get("ok", false))
			and str(collision.get("error", "")).contains("blocked")
		),
		"placement preview rejects collision with an island obstacle"
	)
	_check(
		_player.inventory.serialize_state() == before,
		"all invalid previews preserve resources and inventory revision"
	)
	_island.remove_child(obstacle)
	obstacle.queue_free()
	await _wait_physics_frames(2)
	_construction.cancel_build_mode()


func _test_valid_construction_and_workstation() -> void:
	_construction.open_build_mode()
	_construction.select_building(WORKBENCH_BUILDING_ID)
	_construction.set_placement_mode(&"free")
	var workbench_preview: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 3.0, 4.0)
	)
	_check(bool(workbench_preview.get("ok", false)), "valid free-placement preview is accepted")
	_check(
		(
			_construction._preview != null
			and _construction._preview.get_node_or_null("StructureCollision") == null
		),
		"placement preview is translucent visual-only and has no gameplay collision"
	)
	var wood_before: int = _player.inventory.get_item_count(WOOD_ID)
	var stone_before: int = _player.inventory.get_item_count(STONE_ID)
	var workbench_result: Dictionary = _construction.confirm_placement()
	_check(bool(workbench_result.get("ok", false)), "valid workbench placement is confirmed")
	_check(
		(
			_player.inventory.get_item_count(WOOD_ID) == wood_before - 4
			and _player.inventory.get_item_count(STONE_ID) == stone_before - 2
		),
		"building costs consume exactly the configured wood and stone"
	)
	var workbench_id: StringName = StringName(workbench_result.get("structure_id", ""))
	var workbench: PlacedStructure = _island.get_placed_structure(workbench_id)
	_check(
		workbench != null and workbench.definition.workstation_id == WORKBENCH_STATION_ID,
		"placed field workbench exposes its stable workstation capability"
	)
	if workbench != null:
		_check(
			(
				workbench.is_interaction_available(_player)
				and workbench.get_interaction_prompt(_player) == "Use Field Workbench"
			),
			"placed workstation exposes the shared interaction contract and contextual prompt"
		)
		_player.interaction_attempted.emit(workbench)
		_check(
			_requested_station_id == WORKBENCH_STATION_ID,
			"workstation interaction routes to the correct crafting station UI flow"
		)
	var duplicate_preview: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 3.0, 4.0)
	)
	_check(
		(
			not bool(duplicate_preview.get("ok", false))
			and str(duplicate_preview.get("error", "")).contains("overlaps")
		),
		"structure footprint overlap is rejected after placement"
	)

	var workbench_floor: float = _island.get_surface_height(3.0, 6.0)
	_player.global_position = _island.to_global(Vector3(3.0, workbench_floor + 1.0, 6.0))
	_player.velocity = Vector3.ZERO
	_check(
		_construction.get_nearby_station_id() == WORKBENCH_STATION_ID,
		"nearby station lookup enables the placed workbench within range"
	)
	for _index in range(4):
		var selected_recipe: Dictionary = _crafting.begin_craft(
			WORKBENCH_PLANK_RECIPE_ID, _player.inventory, _construction.get_nearby_station_id()
		)
		var craft_result: Dictionary = _crafting.confirm_pending_craft(
			_construction.get_nearby_station_id()
		)
		_check(
			bool(selected_recipe.get("ok", false)) and bool(craft_result.get("ok", false)),
			"nearby workbench recipe processes one atomic timber-plank craft"
		)
	_check(
		_player.inventory.get_item_count(PLANK_ID) == 4,
		"four confirmed workbench crafts produce four construction planks"
	)

	_construction.select_building(PLATFORM_BUILDING_ID)
	_construction.set_placement_mode(&"grid")
	var snapped_preview: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, -3.31, 3.2)
	)
	var snapped_position: Vector3 = snapped_preview.get("local_position", Vector3.ZERO)
	_check(
		(
			bool(snapped_preview.get("ok", false))
			and is_equal_approx(snapped_position.x, -3.6)
			and is_equal_approx(snapped_position.z, 3.0)
		),
		"grid mode snaps the free aim point to the selected piece's reusable grid size"
	)
	_construction.rotate_selected()
	var rotated_preview: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, -3.31, 3.2)
	)
	_check(
		(
			bool(rotated_preview.get("ok", false))
			and int(rotated_preview.get("rotation_steps", -1)) == 1
		),
		"rotation advances by a quarter-turn and retains valid placement"
	)
	var platform_result: Dictionary = _construction.confirm_placement()
	var platform_id: StringName = StringName(platform_result.get("structure_id", ""))
	_check(bool(platform_result.get("ok", false)), "grid-snapped platform places successfully")
	_check(
		_player.inventory.get_item_count(PLANK_ID) == 0,
		"platform construction deducts its exact four-plank material cost"
	)
	var platform: PlacedStructure = _island.get_placed_structure(platform_id)
	_check(
		platform != null and platform.placement_mode == &"grid" and platform.rotation_steps == 1,
		"persistable structure records its snap mode and quarter-turn rotation"
	)

	_player.inventory.add_item(WOOD_ID, 4)
	for _index in range(2):
		var plank_selection: Dictionary = _crafting.begin_craft(
			WORKBENCH_PLANK_RECIPE_ID, _player.inventory, WORKBENCH_STATION_ID
		)
		var plank_result: Dictionary = _crafting.confirm_pending_craft(WORKBENCH_STATION_ID)
		_check(
			bool(plank_selection.get("ok", false)) and bool(plank_result.get("ok", false)),
			"additional plank recipe remains available at the placed station"
		)
	var cord_selection: Dictionary = _crafting.begin_craft(
		HAND_CORD_RECIPE_ID, _player.inventory, &"hand"
	)
	var cord_result: Dictionary = _crafting.confirm_pending_craft(&"hand")
	_check(
		(
			bool(cord_selection.get("ok", false))
			and bool(cord_result.get("ok", false))
			and _player.inventory.get_item_count(CORD_ID) == 2
		),
		"hand-crafting a second cord supplies the modular screen recipe"
	)
	_construction.select_building(SCREEN_BUILDING_ID)
	_construction.set_placement_mode(&"free")
	_construction.rotate_selected()
	var free_preview: Dictionary = _construction.preview_at_world_position(
		_world_point(_island, 2.4, -0.8)
	)
	var free_position: Vector3 = free_preview.get("local_position", Vector3.ZERO)
	_check(
		(
			bool(free_preview.get("ok", false))
			and is_equal_approx(free_position.x, 2.4)
			and is_equal_approx(free_position.z, -0.8)
			and int(free_preview.get("rotation_steps", -1)) == 1
		),
		"free mode preserves exact coordinates and supports rotated modular screens"
	)
	var screen_result: Dictionary = _construction.confirm_placement()
	_check(bool(screen_result.get("ok", false)), "woven screen can be freely placed")
	_check(
		(
			_player.inventory.get_item_count(PLANK_ID) == 0
			and _player.inventory.get_item_count(CORD_ID) == 0
		),
		"screen placement atomically consumes plank and cord material costs"
	)
	_check(
		_island.get_placed_structures().size() == 3,
		"island owns three stable, runtime-registered structure instances"
	)
	_hud.update_construction_state(_construction.get_current_state())
	_check(
		_hud._build_panel.visible and _hud._place_button.disabled,
		"build UI mirrors invalid preview state and disables unsafe confirmation"
	)


func _test_structure_persistence_and_legacy_fixtures() -> void:
	var runtime_state: Dictionary = _island.serialize_runtime_state()
	_check(
		(
			_island.can_restore_runtime_state(runtime_state)
			and runtime_state.get("structures", []).size() == 3
		),
		"island serializer validates every placed structure and stable transform"
	)
	var legacy_m3_runtime: Dictionary = runtime_state.duplicate(true)
	legacy_m3_runtime.erase("structures")
	legacy_m3_runtime.erase("next_structure_ordinal")
	_check(
		_island.can_restore_runtime_state(legacy_m3_runtime),
		"M3 active-island runtime fixture without M4 structure fields remains compatible"
	)
	var duplicate_runtime: Dictionary = runtime_state.duplicate(true)
	var duplicate_structures: Array = duplicate_runtime["structures"]
	duplicate_structures.append(duplicate_structures[0].duplicate(true))
	duplicate_runtime["structures"] = duplicate_structures
	_check(
		not _island.can_restore_runtime_state(duplicate_runtime),
		"structure restore rejects duplicate stable instance IDs before mutation"
	)
	var malformed_runtime: Dictionary = runtime_state.duplicate(true)
	var malformed_structures: Array = malformed_runtime["structures"]
	var malformed_structure: Dictionary = malformed_structures[0].duplicate(true)
	malformed_structure["building_id"] = "solarworld.building.unknown"
	malformed_structures[0] = malformed_structure
	malformed_runtime["structures"] = malformed_structures
	_check(
		not _island.can_restore_runtime_state(malformed_runtime),
		"structure restore rejects unknown definitions and malformed building data"
	)
	var invalid_rotation_runtime: Dictionary = runtime_state.duplicate(true)
	var invalid_rotation_structures: Array = invalid_rotation_runtime["structures"]
	var invalid_rotation_structure: Dictionary = invalid_rotation_structures[0].duplicate(true)
	invalid_rotation_structure["rotation_steps"] = 4
	invalid_rotation_structures[0] = invalid_rotation_structure
	invalid_rotation_runtime["structures"] = invalid_rotation_structures
	_check(
		not _island.can_restore_runtime_state(invalid_rotation_runtime),
		"structure restore rejects out-of-range rotation data"
	)
	var overlap_runtime: Dictionary = runtime_state.duplicate(true)
	var overlap_structures: Array = overlap_runtime["structures"]
	var overlapping_structure: Dictionary = overlap_structures[1].duplicate(true)
	overlapping_structure["position"] = overlap_structures[0]["position"].duplicate()
	overlap_structures[1] = overlapping_structure
	overlap_runtime["structures"] = overlap_structures
	_check(
		not _island.can_restore_runtime_state(overlap_runtime),
		"structure restore rejects overlapping saved footprints before mutation"
	)
	var out_of_bounds_runtime: Dictionary = runtime_state.duplicate(true)
	var out_of_bounds_structures: Array = out_of_bounds_runtime["structures"]
	var out_of_bounds_structure: Dictionary = out_of_bounds_structures[0].duplicate(true)
	out_of_bounds_structure["position"] = [20.0, 0.0, 15.0]
	out_of_bounds_structures[0] = out_of_bounds_structure
	out_of_bounds_runtime["structures"] = out_of_bounds_structures
	_check(
		not _island.can_restore_runtime_state(out_of_bounds_runtime),
		"structure restore rejects a saved instance outside the safe island surface"
	)
	var invalid_ordinal_runtime: Dictionary = runtime_state.duplicate(true)
	invalid_ordinal_runtime["next_structure_ordinal"] = 9000000000000001
	_check(
		not _island.can_restore_runtime_state(invalid_ordinal_runtime),
		"structure restore rejects an unsafe next-ID ordinal"
	)
	var invalid_id_runtime: Dictionary = runtime_state.duplicate(true)
	var invalid_id_structures: Array = invalid_id_runtime["structures"]
	var invalid_id_structure: Dictionary = invalid_id_structures[0].duplicate(true)
	invalid_id_structure["structure_id"] = "%s.structure.+1" % str(_island.definition.island_id)
	invalid_id_structures[0] = invalid_id_structure
	invalid_id_runtime["structures"] = invalid_id_structures
	_check(
		not _island.can_restore_runtime_state(invalid_id_runtime),
		"structure restore rejects malformed stable instance IDs"
	)
	var oversized_runtime: Dictionary = runtime_state.duplicate(true)
	var oversized_structures: Array = oversized_runtime["structures"]
	for _index in range(256):
		oversized_structures.append({})
	oversized_runtime["structures"] = oversized_structures
	_check(
		not _island.can_restore_runtime_state(oversized_runtime),
		"structure restore enforces the per-island persisted instance limit"
	)
	var malformed_world: Dictionary = _world_manager.serialize_state()
	var before_malformed_restore: Dictionary = _world_manager.serialize_state()
	var descriptor: Dictionary = malformed_world["active_island"]
	descriptor["runtime_state"] = duplicate_runtime
	malformed_world["active_island"] = descriptor
	_check(
		(
			not _world_manager.can_restore_state(malformed_world)
			and _world_manager.serialize_state() == before_malformed_restore
		),
		"WorldManager preflight rejects duplicate building data without changing live state"
	)

	var m2_identity_only: Dictionary = {
		"schema_version": 1,
		"active_island_id": str(_island.definition.island_id),
		"discovered_island_ids": [str(_island.definition.island_id)],
	}
	_check(
		_world_manager.can_restore_state(m2_identity_only),
		"M2 identity-only world fixture remains accepted after adding construction state"
	)

	var saved_world: Dictionary = _world_manager.serialize_state()
	var saved_inventory: Dictionary = _player.inventory.serialize_state()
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
		"building and inventory snapshot round-trips through the unchanged SaveManager envelope"
	)
	var loaded_snapshot: Dictionary = load_result.get("data", {})
	var loaded_world: Variant = loaded_snapshot.get("world", {})
	_island.reset_runtime_state()
	var restored: bool = (
		_world_manager.restore_state(loaded_world) if loaded_world is Dictionary else false
	)
	var restored_world: Dictionary = _world_manager.serialize_state()
	var saved_descriptor: Dictionary = saved_world.get("active_island", {})
	var saved_runtime: Dictionary = saved_descriptor.get("runtime_state", {})
	var restored_descriptor: Dictionary = restored_world.get("active_island", {})
	var restored_runtime: Dictionary = restored_descriptor.get("runtime_state", {})
	_check(
		(
			restored
			and _island.get_placed_structures().size() == 3
			and restored_runtime.get("structures", []) == saved_runtime.get("structures", [])
			and (
				int(restored_runtime.get("next_structure_ordinal", -1))
				== int(saved_runtime.get("next_structure_ordinal", -2))
			)
		),
		"save/load restore reconstructs exact structure IDs, placement modes, rotations, and ordinals"
	)
	var inventory_restore: Dictionary = _player.inventory.restore_state(saved_inventory)
	_check(
		(
			bool(inventory_restore.get("ok", false))
			and (
				_player.inventory.serialize_state().get("slots", [])
				== saved_inventory.get("slots", [])
			)
		),
		"inventory saved alongside structures restores without changing the save schema"
	)


func _test_refunds_and_capacity_failure() -> void:
	var platform: PlacedStructure = _find_structure(PLATFORM_BUILDING_ID)
	var screen: PlacedStructure = _find_structure(SCREEN_BUILDING_ID)
	var workbench: PlacedStructure = _find_structure(WORKBENCH_BUILDING_ID)
	_check(
		platform != null and screen != null and workbench != null,
		"restored island retains each construction fixture for dismantling checks"
	)
	if platform == null or screen == null or workbench == null:
		return
	_construction.set_dismantle_mode(true)
	var platform_id: StringName = platform.structure_id
	var platform_floor: float = _island.get_surface_height(
		platform.position.x, platform.position.z + 3.5
	)
	_player.global_position = _island.to_global(
		Vector3(platform.position.x, platform_floor + 1.0, platform.position.z + 3.5)
	)
	_player.velocity = Vector3.ZERO
	_check(
		_construction.select_dismantle_target(platform_id),
		"nearby placed structure becomes a valid dismantle target"
	)
	_player.inventory.reset_to_defaults()
	for index in range(_player.inventory.get_slot_count()):
		_player.inventory.add_item(FIBER_ID, 1, {"reserved_slot": index})
	var full_before: Dictionary = _player.inventory.serialize_state()
	var blocked_dismantle: Dictionary = _construction.confirm_dismantle()
	_check(
		(
			not bool(blocked_dismantle.get("ok", false))
			and _island.get_placed_structure(platform_id) != null
			and _player.inventory.serialize_state() == full_before
		),
		"full inventory prevents removal and preserves the structure and all stacks"
	)

	_player.inventory.reset_to_defaults()
	_check(
		_construction.select_dismantle_target(platform_id),
		"platform can be reselected for dismantling"
	)
	var platform_refund: Dictionary = _construction.confirm_dismantle()
	_check(
		(
			bool(platform_refund.get("ok", false))
			and _island.get_placed_structure(platform_id) == null
			and _player.inventory.get_item_count(PLANK_ID) == 4
		),
		"successful dismantling removes the platform and refunds its exact plank cost"
	)

	var screen_id: StringName = screen.structure_id
	var screen_floor: float = _island.get_surface_height(screen.position.x, screen.position.z + 3.5)
	_player.global_position = _island.to_global(
		Vector3(screen.position.x, screen_floor + 1.0, screen.position.z + 3.5)
	)
	_check(_construction.select_dismantle_target(screen_id), "screen can be selected for removal")
	var screen_refund: Dictionary = _construction.confirm_dismantle()
	_check(
		(
			bool(screen_refund.get("ok", false))
			and _player.inventory.get_item_count(PLANK_ID) == 6
			and _player.inventory.get_item_count(CORD_ID) == 2
		),
		"multi-material screen dismantling refunds both exact ingredient stacks"
	)

	var workbench_id: StringName = workbench.structure_id
	var workbench_floor: float = _island.get_surface_height(3.0, 6.0)
	_player.global_position = _island.to_global(Vector3(3.0, workbench_floor + 1.0, 6.0))
	_check(
		_construction.select_dismantle_target(workbench_id), "workbench can be selected for removal"
	)
	var workbench_refund: Dictionary = _construction.confirm_dismantle()
	_check(
		(
			bool(workbench_refund.get("ok", false))
			and _player.inventory.get_item_count(WOOD_ID) == 4
			and _player.inventory.get_item_count(STONE_ID) == 2
		),
		"station dismantling returns its original construction materials"
	)
	_construction.cancel_build_mode()


func _new_inventory(owner_id: StringName, slot_count: int) -> InventorySystem:
	var inventory: InventorySystem = INVENTORY_SYSTEM_SCRIPT.new() as InventorySystem
	inventory.owner_id = owner_id
	inventory.starting_slots = slot_count
	inventory.definition_paths = _all_item_paths
	_game.add_child(inventory)
	return inventory


func _find_building_button(display_name: String) -> Button:
	for child in _hud._building_list.get_children():
		var button: Button = child as Button
		if button != null and button.text.begins_with(display_name):
			return button
	return null


func _find_structure(building_id: StringName) -> PlacedStructure:
	for structure in _island.get_placed_structures():
		if structure.definition != null and structure.definition.building_id == building_id:
			return structure
	return null


func _world_point(island: IslandScene, x: float, z: float) -> Vector3:
	return island.to_global(Vector3(x, island.get_surface_height(x, z), z))


func _wait_physics_frames(frame_count: int) -> void:
	for _frame in range(frame_count):
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % description)
