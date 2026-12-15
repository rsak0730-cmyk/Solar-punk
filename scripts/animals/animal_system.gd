class_name AnimalSystem
extends Node

signal animal_state_changed(state: Dictionary)

const INVITE_COSTS: Array[Dictionary] = [
	{"item_id": &"solarworld.material.plant_fiber", "quantity": 2},
	{"item_id": &"solarworld.food.forager_meal", "quantity": 1},
]
const SPAWN_OFFSETS: Array[Vector2] = [
	Vector2(2.2, 0.0),
	Vector2(-2.2, 0.0),
	Vector2(0.0, 2.2),
	Vector2(0.0, -2.2),
	Vector2(1.7, 1.7),
	Vector2(-1.7, 1.7),
	Vector2(1.7, -1.7),
	Vector2(-1.7, -1.7),
]

var catalog: AnimalCatalog = AnimalCatalog.new()
var player: PlayerController
var world_manager: WorldManager


func configure(player_controller: PlayerController, active_world_manager: WorldManager) -> bool:
	player = player_controller
	world_manager = active_world_manager
	if player == null or world_manager == null or not catalog.load_default_definitions():
		push_error(
			"AnimalSystem requires a player, WorldManager, and validated species definitions."
		)
		return false
	if (
		player.inventory.get_definition(StringName(INVITE_COSTS[0]["item_id"])) == null
		or player.inventory.get_definition(StringName(INVITE_COSTS[1]["item_id"])) == null
	):
		push_error("Animal invitation materials are not registered in player inventory.")
		return false
	return true


func get_species() -> Array[AnimalDefinition]:
	return catalog.get_definitions()


func get_animals() -> Array[FarmAnimal]:
	var island: IslandScene = _active_island()
	return island.get_farm_runtime().get_animals() if island != null else []


func spawn_animal(species_id: StringName, local_position: Vector3) -> Dictionary:
	var island: IslandScene = _active_island()
	if island == null or catalog.get_definition(species_id) == null:
		return {"ok": false, "error": "Species or active island is unavailable."}
	var outcome: Dictionary = island.get_farm_runtime().spawn_animal(species_id, local_position)
	if bool(outcome.get("ok", false)):
		animal_state_changed.emit({"ok": true, "animal_id": outcome["animal_id"]})
	return outcome


func invite_near_player(species_id: StringName) -> Dictionary:
	var island: IslandScene = _active_island()
	if (
		island == null
		or player == null
		or catalog.get_definition(species_id) == null
		or not is_instance_valid(player)
	):
		return {"ok": false, "error": "A player, active island, and known species are required."}
	var validation: Dictionary = player.inventory.transact(INVITE_COSTS, [], true)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "error": "Two plant fiber and one Forager's Meal invite a Mossback."}
	var player_local: Vector3 = island.to_local(player.global_position)
	var local_position: Vector3 = Vector3.ZERO
	var found_position: bool = false
	for offset in SPAWN_OFFSETS:
		var candidate := Vector2(player_local.x, player_local.z) + offset
		if not island.get_farm_runtime().is_animal_position_valid(candidate):
			continue
		local_position = Vector3(
			candidate.x, island.get_surface_height(candidate.x, candidate.y), candidate.y
		)
		found_position = true
		break
	if not found_position:
		return {"ok": false, "error": "There is no safe, clear place nearby for the animal."}
	var paid: Dictionary = player.inventory.transact(INVITE_COSTS, [])
	if not bool(paid.get("ok", false)):
		return paid
	var outcome: Dictionary = island.get_farm_runtime().spawn_animal(species_id, local_position)
	if not bool(outcome.get("ok", false)):
		player.inventory.transact([], INVITE_COSTS)
		return outcome
	animal_state_changed.emit({"ok": true, "animal_id": outcome["animal_id"]})
	outcome["feedback"] = (
		"%s joined your island. Keep a Forager's Meal handy to earn its trust."
		% catalog.get_definition(species_id).display_name
	)
	return outcome


func place_animal(animal_id: StringName, local_position: Vector3) -> Dictionary:
	var island: IslandScene = _active_island()
	if island == null:
		return {"ok": false, "error": "An active island is required."}
	var animal: FarmAnimal = island.get_farm_runtime().get_animal(animal_id)
	if animal == null or not is_instance_valid(animal):
		return {"ok": false, "error": "Animal ID is unknown on the active island."}
	if not animal.set_local_position(local_position):
		return {"ok": false, "error": "Animal placement is outside safe, clear island ground."}
	animal_state_changed.emit({"ok": true, "animal_id": animal_id, "position": local_position})
	return {"ok": true, "animal_id": animal_id, "position": local_position}


func _active_island() -> IslandScene:
	return world_manager.get_active_island() if world_manager != null else null
