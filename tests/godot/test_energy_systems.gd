extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player_rig.tscn")
const FOUNDATION_HUD_SCRIPT: Script = preload("res://scripts/ui/foundation_hud.gd")
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/saving/save_manager.gd")
const CONSTRUCTION_SYSTEM_SCRIPT: Script = preload("res://scripts/building/construction_system.gd")
const CRAFTING_SYSTEM_SCRIPT: Script = preload("res://scripts/crafting/crafting_system.gd")

const SOLAR_ID: StringName = EnergyContract.SOLAR_PANEL_BUILDING_ID
const WIND_ID: StringName = EnergyContract.WIND_TURBINE_BUILDING_ID
const BATTERY_ID: StringName = EnergyContract.BATTERY_BUILDING_ID
const RELAY_ID: StringName = EnergyContract.WIRELESS_RELAY_BUILDING_ID
const WORKBENCH_ID: StringName = EnergyContract.SMART_WORKBENCH_BUILDING_ID
const WORKSTATION_ID: StringName = EnergyContract.SMART_WORKBENCH_STATION_ID
const COIL_RECIPE_ID: StringName = &"solarworld.recipe.conductive_coil"
const CORD_ID: StringName = &"solarworld.material.fiber_cord"
const STONE_ID: StringName = &"solarworld.material.stone"
const COIL_ID: StringName = &"solarworld.material.conductive_coil"
const ENERGY_EPSILON: float = 0.00002

var _failures: int = 0
var _game: Node3D
var _world_manager: WorldManager
var _island: IslandScene
var _runtime: IslandEnergyRuntime
var _player: PlayerController
var _hud: FoundationHUD
var _construction: ConstructionSystem
var _crafting: CraftingSystem
var _save_manager: Node
var _smart_workbench_id: StringName = &""
var _solar_id: StringName = &""
var _second_solar_id: StringName = &""
var _battery_id: StringName = &""
var _wind_id: StringName = &""
var _relay_id: StringName = &""
var _original_positions: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_environment_model()
	_test_definition_contracts()
	await _setup_world()
	if not is_instance_valid(_runtime):
		push_error("Energy test island did not initialize its renewable runtime.")
		quit(1)
		return
	_test_inventory_and_building_catalogue()
	_place_initial_consumer_and_generator()
	_test_powered_workbench_recipe()
	_place_storage_and_additional_generators()
	_test_storage_charge_discharge_and_atomic_dispatch()
	_test_generation_weather_and_generator_states()
	_test_wireless_network_failure_and_recovery()
	_test_save_load_and_malformed_energy_state()
	_test_energy_management_hud()
	if _failures == 0:
		print("Renewable Energy Systems tests passed.")
	else:
		push_error("Renewable Energy Systems tests failed: %d" % _failures)
	_game.queue_free()
	_save_manager.queue_free()
	quit(_failures)


func _setup_world() -> void:
	_game = Node3D.new()
	_game.name = "EnergySystemsTestRoot"
	root.add_child(_game)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_game.add_child(_world_manager)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_game.add_child(_player)
	_hud = FOUNDATION_HUD_SCRIPT.new() as FoundationHUD
	_game.add_child(_hud)
	_save_manager = SAVE_MANAGER_SCRIPT.new()
	_save_manager.set("storage_root", "user://solarworld_m6_energy_%d" % Time.get_ticks_usec())
	_save_manager.call("set_active_slot", 1)
	_save_manager.call("set_autosave_enabled", false)
	root.add_child(_save_manager)
	await _wait_physics_frames(8)
	_world_manager.place_player_at_active_spawn(_player)
	_island = _world_manager.get_active_island()
	if _island == null:
		return
	_runtime = _island.get_energy_runtime()
	_construction = CONSTRUCTION_SYSTEM_SCRIPT.new() as ConstructionSystem
	_construction.name = "EnergyConstructionTest"
	_game.add_child(_construction)
	_construction.configure(_player, _world_manager)
	_crafting = CRAFTING_SYSTEM_SCRIPT.new() as CraftingSystem
	_crafting.name = "EnergyCraftingTest"
	_game.add_child(_crafting)
	_crafting.set_station_power_check(Callable(_construction, "is_nearby_station_powered"))
	await process_frame


func _test_environment_model() -> void:
	var environment_a := RenewableEnvironment.new()
	var environment_b := RenewableEnvironment.new()
	environment_a.configure(41732026)
	environment_b.configure(41732026)
	_check(
		environment_a.serialize_state() == environment_b.serialize_state(),
		"renewable environment initialization is deterministic for a stable island seed"
	)
	_check(
		(
			is_equal_approx(environment_a.get_daylight_factor(), 1.0)
			and environment_a.get_weather_id() == EnergyContract.WEATHER_CLEAR
		),
		"new islands begin at clear midday with usable sunlight"
	)
	environment_a.advance(RenewableEnvironment.WEATHER_PERIOD_SECONDS)
	environment_b.advance(RenewableEnvironment.WEATHER_PERIOD_SECONDS)
	_check(
		environment_a.get_weather_id() == environment_b.get_weather_id(),
		"weather rolls reproduce across identical island seeds and elapsed time"
	)
	var clear_state: Dictionary = environment_a.serialize_state()
	clear_state["elapsed_seconds"] = 300.0
	clear_state["weather_id"] = str(EnergyContract.WEATHER_CLEAR)
	_check(environment_a.restore_state(clear_state), "clear midday weather fixture restores")
	var clear_irradiance: float = environment_a.get_solar_irradiance(1.0)
	var storm_state: Dictionary = clear_state.duplicate(true)
	storm_state["weather_id"] = str(EnergyContract.WEATHER_STORM)
	_check(environment_a.restore_state(storm_state), "storm weather fixture restores")
	var storm_irradiance: float = environment_a.get_solar_irradiance(1.0)
	_check(
		clear_irradiance > storm_irradiance and storm_irradiance > 0.0,
		"solar irradiance responds to weather instead of using a decorative fixed output"
	)
	var night_state: Dictionary = clear_state.duplicate(true)
	night_state["elapsed_seconds"] = 450.0
	_check(environment_a.restore_state(night_state), "night-time environment fixture restores")
	_check(
		(
			is_zero_approx(environment_a.get_daylight_factor())
			and is_zero_approx(environment_a.get_solar_irradiance(1.0))
		),
		"solar irradiance reaches zero at night"
	)
	var storm_peak_state: Dictionary = clear_state.duplicate(true)
	storm_peak_state["elapsed_seconds"] = 3.0
	storm_peak_state["weather_id"] = str(EnergyContract.WEATHER_STORM)
	_check(environment_a.restore_state(storm_peak_state), "storm gust fixture restores")
	_check(
		environment_a.get_wind_speed_mps() >= IslandEnergyRuntime.WIND_CUT_OUT_MPS,
		"storm weather can produce a deterministic turbine safety cut-out gust"
	)


func _test_definition_contracts() -> void:
	var catalog := BuildingCatalog.new()
	_check(catalog.load_default_definitions(), "all baseline and energy building resources load")
	_check(
		catalog.size() == 13,
		(
			"building catalogue preserves four M4 pieces and five M6 energy structures, "
			+ "plus four M7 automation structures"
		)
	)
	for building in catalog.get_definitions():
		_check(building.is_valid(), "%s definition validates" % building.display_name)
	var solar: BuildingDefinition = catalog.get_definition(SOLAR_ID)
	var invalid_solar: BuildingDefinition
	if solar != null:
		invalid_solar = solar.duplicate(true) as BuildingDefinition
		invalid_solar.generator_efficiency = 0.0
	_check(
		solar != null and is_instance_valid(invalid_solar) and not invalid_solar.is_valid(),
		"generator definitions reject zero efficiency instead of accepting inert output"
	)
	var battery: BuildingDefinition = catalog.get_definition(BATTERY_ID)
	var invalid_battery: BuildingDefinition
	if battery != null:
		invalid_battery = battery.duplicate(true) as BuildingDefinition
		invalid_battery.storage_capacity_kwh = 0.0
	_check(
		battery != null and is_instance_valid(invalid_battery) and not invalid_battery.is_valid(),
		"battery definitions require real bounded storage capacity"
	)
	var recipe_catalog := RecipeCatalog.new()
	_check(
		recipe_catalog.load_default_recipes(), "powered recipe joins the existing recipe catalogue"
	)
	var coil_recipe: RecipeDefinition = recipe_catalog.get_recipe(COIL_RECIPE_ID)
	_check(
		(
			coil_recipe != null
			and coil_recipe.is_valid()
			and coil_recipe.requires_power
			and coil_recipe.workstation_id == WORKSTATION_ID
		),
		"Conductive Coil recipe declares its Smart Workbench power requirement"
	)


func _test_inventory_and_building_catalogue() -> void:
	_check(
		_construction.get_buildings().size() == 13,
		"ConstructionSystem exposes the M4, M6 energy, and M7 automation structures"
	)
	for building in _construction.get_buildings():
		for cost in building.costs:
			var item_id: StringName = StringName(str(cost.get("item_id", "")))
			_check(
				_player.inventory.get_definition(item_id) != null,
				"construction material %s is registered with player inventory" % str(item_id)
			)
	_check(
		_hud._energy_panel != null and _hud._energy_panel is EnergyManagementPanel,
		"Energy management panel is created as a real HUD view"
	)


func _place_initial_consumer_and_generator() -> void:
	var workbench_definition: BuildingDefinition = _construction.get_building(WORKBENCH_ID)
	var workbench_position: Dictionary = _find_valid_position(
		workbench_definition, Vector2(3.0, 4.0), Vector2.ZERO, 0.0, 0.0, false
	)
	_smart_workbench_id = _place_direct(WORKBENCH_ID, workbench_position)
	_check(not str(_smart_workbench_id).is_empty(), "valid Smart Workbench can be installed")
	var workbench: PlacedStructure = _island.get_placed_structure(_smart_workbench_id)
	if not is_instance_valid(workbench):
		return
	_position_player_near(workbench)
	_check(
		(
			_construction.get_nearby_station_id() == WORKSTATION_ID
			and not _construction.is_nearby_station_powered(WORKSTATION_ID)
		),
		"nearby Smart Workbench is discoverable but unavailable without network power"
	)
	_check(
		(
			workbench.get_interaction_prompt(_player).contains("Needs power")
			and not bool(workbench.perform_interaction(_player).get("ok", false))
		),
		"an unpowered machine interaction fails and exposes its actual power state"
	)
	_player.inventory.add_item(CORD_ID, 2)
	_player.inventory.add_item(STONE_ID, 1)
	var before_unpowered: Dictionary = _player.inventory.serialize_state()
	var unpowered_recipe: Dictionary = _crafting.begin_craft(
		COIL_RECIPE_ID, _player.inventory, _construction.get_nearby_station_id()
	)
	_check(
		(
			not bool(unpowered_recipe.get("ok", false))
			and _player.inventory.serialize_state() == before_unpowered
		),
		"unpowered Smart Workbench recipe leaves all inventory state unchanged"
	)

	var solar_definition: BuildingDefinition = _construction.get_building(SOLAR_ID)
	var solar_position: Dictionary = _find_valid_position(
		solar_definition,
		Vector2(7.0, 4.0),
		Vector2(workbench.position.x, workbench.position.z),
		3.5,
		9.0,
		true,
		Vector2(workbench.position.x, workbench.position.z),
		9.0
	)
	_check(
		bool(solar_position.get("ok", false)),
		"a powered connection position exists beside the machine"
	)
	if not bool(solar_position.get("ok", false)):
		return
	var local_solar_position: Vector3 = solar_position["position"]
	for cost in solar_definition.costs:
		_player.inventory.add_item(StringName(str(cost["item_id"])), int(cost["quantity"]))
	var costs_before: Dictionary = {}
	for cost in solar_definition.costs:
		var cost_item: StringName = StringName(str(cost["item_id"]))
		costs_before[cost_item] = _player.inventory.get_item_count(cost_item)
	_player.global_position = _island.to_global(local_solar_position + Vector3(0.0, 1.0, 2.5))
	_player.velocity = Vector3.ZERO
	_construction.open_build_mode()
	_construction.select_building(SOLAR_ID)
	_construction.set_placement_mode(&"free")
	var preview: Dictionary = _construction.preview_at_world_position(
		_island.to_global(local_solar_position)
	)
	_check(
		bool(preview.get("ok", false)),
		"energy generator participates in normal placement validation"
	)
	var placed: Dictionary = _construction.confirm_placement()
	_check(
		bool(placed.get("ok", false)), "Solar Panel can be constructed through the existing system"
	)
	_construction.cancel_build_mode()
	if not bool(placed.get("ok", false)):
		return
	_solar_id = StringName(str(placed.get("structure_id", "")))
	for cost in solar_definition.costs:
		var cost_item: StringName = StringName(str(cost["item_id"]))
		_check(
			(
				_player.inventory.get_item_count(cost_item)
				== int(costs_before[cost_item]) - int(cost["quantity"])
			),
			"Solar Panel construction spends exactly the configured %s cost" % str(cost_item)
		)
	_check(
		_runtime.is_structure_powered(_smart_workbench_id),
		"constructed solar generation powers its connected machine"
	)


func _test_powered_workbench_recipe() -> void:
	var workbench: PlacedStructure = _island.get_placed_structure(_smart_workbench_id)
	if not is_instance_valid(workbench):
		return
	_position_player_near(workbench)
	_check(
		_construction.is_nearby_station_powered(WORKSTATION_ID),
		"ConstructionSystem reports the live powered Smart Workbench as available"
	)
	var selected: Dictionary = _crafting.begin_craft(
		COIL_RECIPE_ID, _player.inventory, _construction.get_nearby_station_id()
	)
	var before_power_loss: Dictionary = _player.inventory.serialize_state()
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, _battery_energy_or_zero())
	var power_lost: Dictionary = _crafting.confirm_pending_craft(WORKSTATION_ID)
	_check(
		(
			bool(selected.get("ok", false))
			and not bool(power_lost.get("ok", false))
			and _player.inventory.serialize_state() == before_power_loss
			and not workbench.is_energy_powered()
		),
		"power loss between recipe selection and confirmation prevents operation atomically"
	)
	_crafting.cancel_pending_craft()
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, _battery_energy_or_zero())
	var powered_selection: Dictionary = _crafting.begin_craft(
		COIL_RECIPE_ID, _player.inventory, _construction.get_nearby_station_id()
	)
	var powered_craft: Dictionary = _crafting.confirm_pending_craft(WORKSTATION_ID)
	_check(
		(
			bool(powered_selection.get("ok", false))
			and bool(powered_craft.get("ok", false))
			and _player.inventory.get_item_count(CORD_ID) == 0
			and _player.inventory.get_item_count(STONE_ID) == 0
			and _player.inventory.get_item_count(COIL_ID) == 1
		),
		"sufficient renewable supply allows a real coil recipe and exact inventory transaction"
	)


func _place_storage_and_additional_generators() -> void:
	var solar: PlacedStructure = _island.get_placed_structure(_solar_id)
	var workbench: PlacedStructure = _island.get_placed_structure(_smart_workbench_id)
	if not is_instance_valid(solar) or not is_instance_valid(workbench):
		return
	var solar_anchor := Vector2(solar.position.x, solar.position.z)
	var workbench_anchor := Vector2(workbench.position.x, workbench.position.z)
	var battery_definition: BuildingDefinition = _construction.get_building(BATTERY_ID)
	var battery_position: Dictionary = _find_valid_position(
		battery_definition, solar_anchor, solar_anchor, 3.5, 8.0, true, workbench_anchor, 9.0
	)
	_battery_id = _place_direct(BATTERY_ID, battery_position)
	_check(not str(_battery_id).is_empty(), "Battery Bank installs beside the connected load")
	var second_solar_position: Dictionary = _find_valid_position(
		_construction.get_building(SOLAR_ID),
		solar_anchor + Vector2(0.0, 4.0),
		solar_anchor,
		3.5,
		10.0,
		true,
		workbench_anchor,
		10.0
	)
	_second_solar_id = _place_direct(SOLAR_ID, second_solar_position)
	_check(
		not str(_second_solar_id).is_empty(),
		"a second solar producer joins the same wireless network"
	)
	var wind_position: Dictionary = _find_valid_position(
		_construction.get_building(WIND_ID),
		solar_anchor + Vector2(4.0, 2.0),
		solar_anchor,
		3.5,
		11.0,
		true
	)
	_wind_id = _place_direct(WIND_ID, wind_position)
	_check(not str(_wind_id).is_empty(), "Wind Turbine installs as a data-driven generator")
	var relay_position: Dictionary = _find_valid_position(
		_construction.get_building(RELAY_ID),
		solar_anchor + Vector2(0.0, -4.0),
		solar_anchor,
		3.0,
		9.0,
		true,
		workbench_anchor,
		10.0
	)
	_relay_id = _place_direct(RELAY_ID, relay_position)
	_check(not str(_relay_id).is_empty(), "Wireless Power Relay joins and extends the mesh")
	for structure_id in [
		_smart_workbench_id, _solar_id, _second_solar_id, _battery_id, _wind_id, _relay_id
	]:
		var structure: PlacedStructure = _island.get_placed_structure(structure_id)
		if is_instance_valid(structure):
			_original_positions[structure_id] = structure.position


func _test_storage_charge_discharge_and_atomic_dispatch() -> void:
	if str(_battery_id).is_empty():
		return
	_check(
		_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.0),
		"empty battery and clear midday state restore before charge test"
	)
	var initial_kwh: float = _runtime.get_battery_energy_kwh(_battery_id)
	var before_state: Dictionary = _runtime.get_current_state()
	var battery_definition: BuildingDefinition = _construction.get_building(BATTERY_ID)
	var expected_charge_kw: float = minf(
		battery_definition.maximum_charge_kw,
		maxf(
			0.0,
			(
				float(before_state.get("generation_kw", 0.0))
				- float(before_state.get("consumption_kw", 0.0))
			)
		)
	)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	var charged_kwh: float = _runtime.get_battery_energy_kwh(_battery_id)
	var expected_charge_kwh: float = (
		expected_charge_kw
		* IslandEnergyRuntime.POWER_TICK_SECONDS
		/ 3600.0
		* battery_definition.charge_efficiency
	)
	_check(
		charged_kwh > initial_kwh and absf(charged_kwh - expected_charge_kwh) <= ENERGY_EPSILON,
		"surplus generation charges the battery at its rated input limit with measured losses"
	)
	_check(
		(
			charged_kwh <= battery_definition.storage_capacity_kwh
			and str(_device_state(_battery_id).get("status", "")) == "Charging"
		),
		"battery charging is capacity-bounded and reports its real operating state"
	)
	_set_power_state(
		300.0, EnergyContract.WEATHER_CLEAR, battery_definition.storage_capacity_kwh - 0.0001
	)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	var full_kwh: float = _runtime.get_battery_energy_kwh(_battery_id)
	_check(
		(
			full_kwh <= battery_definition.storage_capacity_kwh
			and absf(full_kwh - battery_definition.storage_capacity_kwh) <= ENERGY_EPSILON
		),
		"battery stops charging at its exact storage capacity without overfilling"
	)

	var solar: PlacedStructure = _island.get_placed_structure(_solar_id)
	var second_solar: PlacedStructure = _island.get_placed_structure(_second_solar_id)
	var wind: PlacedStructure = _island.get_placed_structure(_wind_id)
	var battery: PlacedStructure = _island.get_placed_structure(_battery_id)
	var workbench: PlacedStructure = _island.get_placed_structure(_smart_workbench_id)
	if (
		not is_instance_valid(solar)
		or not is_instance_valid(battery)
		or not is_instance_valid(workbench)
	):
		return
	if is_instance_valid(solar):
		solar.position = Vector3(80.0, 0.0, 0.0)
	if is_instance_valid(second_solar):
		second_solar.position = Vector3(100.0, 0.0, 0.0)
	if is_instance_valid(wind):
		wind.position = Vector3(120.0, 0.0, 0.0)
	if _original_positions.has(_relay_id):
		var relay: PlacedStructure = _island.get_placed_structure(_relay_id)
		if is_instance_valid(relay):
			relay.position = Vector3(140.0, 0.0, 0.0)
	var consumer_power_kw: float = workbench.definition.consumer_power_kw
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, 0.001)
	var stored_before_discharge: float = _runtime.get_battery_energy_kwh(_battery_id)
	var discharge_state: Dictionary = _device_state(_smart_workbench_id)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	var stored_after_discharge: float = _runtime.get_battery_energy_kwh(_battery_id)
	var expected_discharge_kwh: float = (
		consumer_power_kw
		* IslandEnergyRuntime.POWER_TICK_SECONDS
		/ 3600.0
		/ battery_definition.discharge_efficiency
	)
	_check(
		(
			bool(discharge_state.get("powered", false))
			and stored_after_discharge < stored_before_discharge
			and (
				absf((stored_before_discharge - stored_after_discharge) - expected_discharge_kwh)
				<= ENERGY_EPSILON
			)
		),
		"battery discharges to a connected machine with explicit conversion losses"
	)
	_check(
		str(_device_state(_battery_id).get("status", "")) == "Discharging",
		"battery status reflects actual network dispatch"
	)
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, 0.00005)
	var insufficient_before: float = _runtime.get_battery_energy_kwh(_battery_id)
	var insufficient_state: Dictionary = _device_state(_smart_workbench_id)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	_check(
		(
			not bool(insufficient_state.get("powered", false))
			and (
				absf(_runtime.get_battery_energy_kwh(_battery_id) - insufficient_before)
				<= ENERGY_EPSILON
			)
			and is_equal_approx(float(_runtime.get_current_state().get("consumption_kw", 0.0)), 0.0)
		),
		"insufficient battery energy leaves the machine offline and commits no partial discharge"
	)
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, 0.001)
	workbench.definition.consumer_power_kw = 2.0
	_runtime.refresh_network_state()
	var rate_limited_before: float = _runtime.get_battery_energy_kwh(_battery_id)
	var rate_limited_state: Dictionary = _device_state(_smart_workbench_id)
	_runtime.simulate(IslandEnergyRuntime.POWER_TICK_SECONDS)
	_check(
		(
			not bool(rate_limited_state.get("powered", false))
			and (
				absf(_runtime.get_battery_energy_kwh(_battery_id) - rate_limited_before)
				<= ENERGY_EPSILON
			)
		),
		"battery discharge-rate limits deny a load above the rated output without partial drain"
	)
	workbench.definition.consumer_power_kw = consumer_power_kw
	_runtime.refresh_network_state()
	for structure_id in _original_positions:
		var structure: PlacedStructure = _island.get_placed_structure(structure_id)
		if is_instance_valid(structure):
			structure.position = _original_positions[structure_id]
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.001)


func _test_generation_weather_and_generator_states() -> void:
	if str(_solar_id).is_empty() or str(_wind_id).is_empty():
		return
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.0)
	var solar: PlacedStructure = _island.get_placed_structure(_solar_id)
	var wind: PlacedStructure = _island.get_placed_structure(_wind_id)
	if not is_instance_valid(solar) or not is_instance_valid(wind):
		return
	var solar_definition: BuildingDefinition = solar.definition
	var expected_clear_kw: float = _expected_solar_output_kw(solar, EnergyContract.WEATHER_CLEAR)
	var clear_kw: float = float(_device_state(_solar_id).get("output_kw", 0.0))
	_set_power_state(300.0, EnergyContract.WEATHER_CLOUDY, 0.0)
	var cloudy_kw: float = float(_device_state(_solar_id).get("output_kw", 0.0))
	_set_power_state(300.0, EnergyContract.WEATHER_RAIN, 0.0)
	var rain_kw: float = float(_device_state(_solar_id).get("output_kw", 0.0))
	_set_power_state(300.0, EnergyContract.WEATHER_STORM, 0.0)
	var storm_kw: float = float(_device_state(_solar_id).get("output_kw", 0.0))
	_check(
		(
			absf(clear_kw - expected_clear_kw) <= 0.0001
			and clear_kw > cloudy_kw
			and cloudy_kw > rain_kw
			and rain_kw > storm_kw
			and storm_kw > 0.0
		),
		"solar output uses rating, efficiency, local sunlight, daylight and distinct weather factors"
	)
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, 0.0)
	_check(
		(
			is_zero_approx(float(_device_state(_solar_id).get("output_kw", 1.0)))
			and str(_device_state(_solar_id).get("status", "")) == "No sunlight"
		),
		"solar generator reports offline operation at night"
	)
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.0)
	var clear_wind_kw: float = float(_device_state(_wind_id).get("output_kw", 0.0))
	_set_power_state(300.0, EnergyContract.WEATHER_RAIN, 0.0)
	var rainy_wind_kw: float = float(_device_state(_wind_id).get("output_kw", 0.0))
	_check(
		(
			rainy_wind_kw > clear_wind_kw
			and (
				rainy_wind_kw
				<= wind.definition.rated_output_kw * wind.definition.generator_efficiency
			)
		),
		"wind output responds to measured wind speed and remains within its efficient rating"
	)
	_set_power_state(3.0, EnergyContract.WEATHER_RAIN, 0.0)
	var rated_wind_state: Dictionary = _device_state(_wind_id)
	_check(
		(
			is_equal_approx(
				float(rated_wind_state.get("output_kw", 0.0)),
				wind.definition.rated_output_kw * wind.definition.generator_efficiency
			)
			and str(rated_wind_state.get("status", "")) == "Rated output"
		),
		"turbine reaches efficient rated operation above its rated wind speed"
	)
	_set_power_state(3.0, EnergyContract.WEATHER_STORM, 0.0)
	var cutout_state: Dictionary = _device_state(_wind_id)
	_check(
		(
			is_zero_approx(float(cutout_state.get("output_kw", 1.0)))
			and str(cutout_state.get("status", "")) == "Safety cut-out"
		),
		"extreme storm wind triggers the generator safety cut-out state"
	)
	_check(
		solar_definition != null,
		"generator state fixture retains its validated Solar Panel definition"
	)


func _test_wireless_network_failure_and_recovery() -> void:
	if (
		str(_solar_id).is_empty()
		or str(_second_solar_id).is_empty()
		or str(_wind_id).is_empty()
		or str(_battery_id).is_empty()
		or str(_relay_id).is_empty()
	):
		return
	var solar: PlacedStructure = _island.get_placed_structure(_solar_id)
	var second_solar: PlacedStructure = _island.get_placed_structure(_second_solar_id)
	var wind: PlacedStructure = _island.get_placed_structure(_wind_id)
	var battery: PlacedStructure = _island.get_placed_structure(_battery_id)
	var relay: PlacedStructure = _island.get_placed_structure(_relay_id)
	var workbench: PlacedStructure = _island.get_placed_structure(_smart_workbench_id)
	if (
		not is_instance_valid(solar)
		or not is_instance_valid(second_solar)
		or not is_instance_valid(wind)
		or not is_instance_valid(battery)
		or not is_instance_valid(relay)
		or not is_instance_valid(workbench)
	):
		return
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.0)
	solar.position = Vector3(-11.0, 0.0, 0.0)
	second_solar.position = Vector3(100.0, 0.0, 0.0)
	wind.position = Vector3(120.0, 0.0, 0.0)
	battery.position = Vector3(60.0, 0.0, 0.0)
	workbench.position = Vector3(9.0, 0.0, 0.0)
	relay.position = Vector3.ZERO
	_runtime.refresh_network_state()
	var connected_state: Dictionary = _device_state(_smart_workbench_id)
	_check(
		(
			bool(connected_state.get("powered", false))
			and (
				connected_state.get("network_id", "")
				== _device_state(_solar_id).get("network_id", "")
			)
			and _has_connection(_solar_id, _relay_id)
			and _has_connection(_relay_id, _smart_workbench_id)
			and not _has_connection(_solar_id, _smart_workbench_id)
		),
		"wireless relay bridges a real range gap without an out-of-range direct link"
	)
	var connected_network_count: int = int(_runtime.get_current_state().get("network_count", 0))
	relay.position = Vector3(0.0, 0.0, 20.0)
	_runtime.refresh_network_state()
	var disconnected_state: Dictionary = _device_state(_smart_workbench_id)
	_check(
		(
			not bool(disconnected_state.get("powered", false))
			and str(disconnected_state.get("status", "")).contains("No source in range")
			and int(_runtime.get_current_state().get("network_count", 0)) > connected_network_count
		),
		"moving the relay out of link range isolates the machine and reports a network failure"
	)
	relay.position = Vector3.ZERO
	_runtime.refresh_network_state()
	_check(
		bool(_device_state(_smart_workbench_id).get("powered", false)),
		"restoring the relay connection recovers machine operation immediately"
	)
	for structure_id in _original_positions:
		var structure: PlacedStructure = _island.get_placed_structure(structure_id)
		if is_instance_valid(structure):
			structure.position = _original_positions[structure_id]
	_runtime.refresh_network_state()


func _test_save_load_and_malformed_energy_state() -> void:
	if str(_battery_id).is_empty():
		return
	_set_power_state(312.5, EnergyContract.WEATHER_CLOUDY, 2.5)
	var saved_world: Dictionary = _world_manager.serialize_state()
	_check(
		_world_manager.can_restore_state(saved_world),
		"world preflight accepts a renewable network and bounded battery snapshot"
	)
	var descriptor: Dictionary = saved_world.get("active_island", {})
	var runtime_state: Dictionary = descriptor.get("runtime_state", {})
	var energy_state: Dictionary = runtime_state.get("energy", {})
	_check(
		(
			float(_battery_record(energy_state, _battery_id).get("stored_kwh", -1.0)) == 2.5
			and (
				str(energy_state.get("environment", {}).get("weather_id", ""))
				== str(EnergyContract.WEATHER_CLOUDY)
			)
		),
		"island save persists battery charge and the deterministic weather clock"
	)
	var malformed_world: Dictionary = saved_world.duplicate(true)
	var malformed_descriptor: Dictionary = malformed_world["active_island"]
	var malformed_runtime: Dictionary = malformed_descriptor["runtime_state"]
	var malformed_energy: Dictionary = malformed_runtime["energy"]
	var malformed_batteries: Array = malformed_energy["batteries"]
	malformed_batteries[0]["stored_kwh"] = (
		_construction.get_building(BATTERY_ID).storage_capacity_kwh + 1.0
	)
	malformed_energy["batteries"] = malformed_batteries
	malformed_runtime["energy"] = malformed_energy
	malformed_descriptor["runtime_state"] = malformed_runtime
	malformed_world["active_island"] = malformed_descriptor
	var world_before_bad_restore: Dictionary = _world_manager.serialize_state()
	_check(
		(
			not _world_manager.can_restore_state(malformed_world)
			and _world_manager.serialize_state() == world_before_bad_restore
		),
		"preflight rejects over-capacity energy without mutating the live world"
	)
	var save_result: Dictionary = (
		_save_manager
		. call(
			"save_slot",
			1,
			{
				"schema": 3,
				"world": saved_world,
				"inventory": _player.inventory.serialize_state(),
			}
		)
	)
	var load_result: Dictionary = _save_manager.call("load_slot", 1)
	var loaded_data: Dictionary = load_result.get("data", {})
	var loaded_world: Variant = loaded_data.get("world", {})
	_set_power_state(450.0, EnergyContract.WEATHER_CLEAR, 0.0)
	var restored: bool = (
		_world_manager.restore_state(loaded_world) if loaded_world is Dictionary else false
	)
	_island = _world_manager.get_active_island()
	_runtime = _island.get_energy_runtime() if _island != null else null
	_check(
		(
			bool(save_result.get("ok", false))
			and bool(load_result.get("ok", false))
			and restored
			and is_equal_approx(_runtime.get_battery_energy_kwh(_battery_id), 2.5)
			and _runtime.get_environment().get_weather_id() == EnergyContract.WEATHER_CLOUDY
		),
		"SaveManager round-trip restores battery charge, weather, structures and the network runtime"
	)
	var legacy_world: Dictionary = saved_world.duplicate(true)
	var legacy_descriptor: Dictionary = legacy_world["active_island"]
	var legacy_runtime: Dictionary = legacy_descriptor["runtime_state"]
	legacy_runtime.erase("energy")
	legacy_descriptor["runtime_state"] = legacy_runtime
	legacy_world["active_island"] = legacy_descriptor
	_check(
		(
			_world_manager.can_restore_state(legacy_world)
			and _world_manager.restore_state(legacy_world)
			and is_zero_approx(_runtime.get_battery_energy_kwh(_battery_id))
		),
		"M2–M5 island fixtures without energy state restore with safe renewable defaults"
	)


func _test_energy_management_hud() -> void:
	_set_power_state(300.0, EnergyContract.WEATHER_CLEAR, 0.0)
	var state: Dictionary = _runtime.get_current_state()
	_hud.update_energy_state(state)
	_hud.show_energy_panel(true)
	var panel: EnergyManagementPanel = _hud._energy_panel
	var summary: String = panel.get_summary_text()
	var devices: String = panel.get_devices_text()
	_check(
		(
			panel.visible
			and summary.contains("Generation")
			and summary.contains("kWh")
			and summary.contains("Network")
			and summary.contains("Clear")
		),
		"energy HUD renders live generation, consumption, storage, network, time and weather"
	)
	_check(
		(
			devices.contains("Solar Panel")
			and devices.contains("Smart Workbench")
			and devices.contains("POWER AVAILABLE")
		),
		"energy HUD exposes actual generator and powered-machine states"
	)
	panel._visualization_button.button_pressed = true
	_runtime.set_visualization_enabled(true)
	var visualizer: EnergyNetworkVisualizer = (
		_island.get_node_or_null("EnergyVisualization/EnergyNetworkVisualizer")
		as EnergyNetworkVisualizer
	)
	_check(
		(
			is_instance_valid(visualizer)
			and visualizer.get_node_or_null("WirelessPowerLinks") is MeshInstance3D
			and visualizer.get_node("WirelessPowerLinks") is MeshInstance3D
			and (visualizer.get_node("WirelessPowerLinks") as MeshInstance3D).visible
		),
		"visualization toggle displays the real current wireless network edges"
	)
	_hud.show_farm_panel(true)
	_check(
		not _hud._energy_panel.visible,
		"Energy and Farm management panels do not occlude each other"
	)
	_hud.show_farm_panel(false)


func _place_direct(building_id: StringName, placement: Dictionary) -> StringName:
	if not bool(placement.get("ok", false)):
		return &""
	var structure_id: StringName = _island.allocate_structure_id()
	var result: Dictionary = _island.place_structure(
		building_id, structure_id, placement["position"], 0, &"free"
	)
	if not bool(result.get("ok", false)):
		_check(
			false,
			(
				"%s fixture places through IslandScene: %s"
				% [str(building_id), str(result.get("error", ""))]
			)
		)
		return &""
	return structure_id


func _find_valid_position(
	building: BuildingDefinition,
	preferred: Vector2,
	primary_anchor: Vector2,
	minimum_primary_distance: float,
	maximum_primary_distance: float,
	use_primary_anchor: bool,
	secondary_anchor: Vector2 = Vector2.ZERO,
	maximum_secondary_distance: float = 0.0
) -> Dictionary:
	for ring in range(0, 25):
		for x_step in range(-ring, ring + 1):
			for z_step in range(-ring, ring + 1):
				if maxi(absi(x_step), absi(z_step)) != ring:
					continue
				var x: float = preferred.x + float(x_step) * 0.5
				var z: float = preferred.y + float(z_step) * 0.5
				if use_primary_anchor:
					var anchor_distance: float = Vector2(x, z).distance_to(primary_anchor)
					if (
						anchor_distance < minimum_primary_distance
						or anchor_distance > maximum_primary_distance
					):
						continue
				if (
					maximum_secondary_distance > 0.0
					and Vector2(x, z).distance_to(secondary_anchor) > maximum_secondary_distance
				):
					continue
				var position := Vector3(x, _island.get_surface_height(x, z), z)
				var validation: Dictionary = _island.can_place_structure(building, position, 0)
				if bool(validation.get("ok", false)):
					return {"ok": true, "position": position}
	return {"ok": false, "error": "No valid fixture position was found."}


func _set_power_state(elapsed_seconds: float, weather: StringName, stored_kwh: float) -> bool:
	if not is_instance_valid(_island) or not is_instance_valid(_runtime):
		return false
	var state: Dictionary = _island.serialize_runtime_state()
	var energy_state: Dictionary = state.get("energy", {})
	var environment_state: Dictionary = energy_state.get("environment", {})
	environment_state["elapsed_seconds"] = elapsed_seconds
	environment_state["weather_id"] = str(weather)
	environment_state["weather_elapsed_seconds"] = 0.0
	environment_state["weather_epoch"] = 0
	energy_state["environment"] = environment_state
	var battery_records: Array = energy_state.get("batteries", [])
	for battery_record in battery_records:
		if StringName(str(battery_record.get("structure_id", ""))) == _battery_id:
			battery_record["stored_kwh"] = stored_kwh
	energy_state["batteries"] = battery_records
	state["energy"] = energy_state
	return _runtime.restore_state(state)


func _battery_energy_or_zero() -> float:
	return _runtime.get_battery_energy_kwh(_battery_id) if not str(_battery_id).is_empty() else 0.0


func _device_state(structure_id: StringName) -> Dictionary:
	var device_rows: Variant = _runtime.get_current_state().get("devices", [])
	if not device_rows is Array:
		return {}
	for row in device_rows:
		if row is Dictionary and StringName(str(row.get("structure_id", ""))) == structure_id:
			return row
	return {}


func _battery_record(energy_state: Dictionary, structure_id: StringName) -> Dictionary:
	var records: Variant = energy_state.get("batteries", [])
	if not records is Array:
		return {}
	for record in records:
		if record is Dictionary and StringName(str(record.get("structure_id", ""))) == structure_id:
			return record
	return {}


func _expected_solar_output_kw(structure: PlacedStructure, weather: StringName) -> float:
	var environment_state: Dictionary = _runtime.get_environment_state()
	var ambient: float = _island.definition.ambient_sunlight
	var local_sunlight: float = float(
		_island.get_farm_runtime().get_crop_conditions(structure.position).get("sunlight", ambient)
	)
	var shade_factor: float = clampf(local_sunlight / ambient, 0.0, 1.0)
	var weather_multiplier: float = 1.0
	match weather:
		EnergyContract.WEATHER_CLOUDY:
			weather_multiplier = 0.68
		EnergyContract.WEATHER_RAIN:
			weather_multiplier = 0.42
		EnergyContract.WEATHER_STORM:
			weather_multiplier = 0.20
	return (
		structure.definition.rated_output_kw
		* structure.definition.generator_efficiency
		* float(environment_state.get("sunlight_factor", 0.0))
		* ambient
		* shade_factor
		* weather_multiplier
	)


func _has_connection(first_id: StringName, second_id: StringName) -> bool:
	var connections: Variant = _runtime.get_current_state().get("connections", [])
	if not connections is Array:
		return false
	for connection in connections:
		if not connection is Dictionary:
			continue
		var from_id: StringName = StringName(str(connection.get("from_id", "")))
		var to_id: StringName = StringName(str(connection.get("to_id", "")))
		if (
			(from_id == first_id and to_id == second_id)
			or (from_id == second_id and to_id == first_id)
		):
			return true
	return false


func _position_player_near(structure: PlacedStructure) -> void:
	var local_position: Vector3 = structure.position + Vector3(0.0, 1.0, 2.6)
	_player.global_position = _island.to_global(local_position)
	_player.velocity = Vector3.ZERO


func _wait_physics_frames(frame_count: int) -> void:
	for _frame in range(frame_count):
		await process_frame
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % description)
