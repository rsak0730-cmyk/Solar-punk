class_name FishingSpot
extends Interactable

const FISHING_SPOT_STATE_VERSION: int = 1

@export var definition: FishingLocationDefinition
@export var stable_id: StringName = &""

var remaining_catches: int = 0
var regeneration_elapsed: float = 0.0
var next_catch_ordinal: int = 1

var _island: IslandScene
var _visual_root: Node3D
var _interaction_area: Area3D


func configure(
	location_definition: FishingLocationDefinition,
	stable_spot_id: StringName,
	island: IslandScene,
	local_position: Vector3
) -> bool:
	if (
		location_definition == null
		or not location_definition.is_valid()
		or str(stable_spot_id).strip_edges().is_empty()
		or island == null
		or not island.contains_world_position(island.to_global(local_position), 0.9)
		or (
			absf(local_position.y - island.get_surface_height(local_position.x, local_position.z))
			> 0.12
		)
	):
		return false
	definition = location_definition
	stable_id = stable_spot_id
	_island = island
	position = local_position
	remaining_catches = definition.initial_stock
	return true


func _ready() -> void:
	if definition == null or not definition.is_valid() or str(stable_id).is_empty():
		push_error("FishingSpot requires a valid definition and stable island ID.")
		return
	add_to_group("fishing_spots")
	_build_visual_and_interaction()


func is_interaction_available(actor: Node) -> bool:
	if (
		not is_instance_valid(actor)
		or not actor is Node3D
		or not is_instance_valid(_island)
		or not (actor.get_node_or_null("Inventory") is InventorySystem)
	):
		return false
	return (
		(actor as Node3D).global_position.distance_to(global_position)
		<= definition.interaction_range_m
	)


func get_interaction_prompt(_actor: Node) -> String:
	if remaining_catches <= 0:
		return "%s · replenishing" % definition.display_name
	return (
		"Fish at %s · %d/%d"
		% [definition.display_name, remaining_catches, definition.stock_capacity]
	)


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return _failure("Move closer to a fishing spot with a compatible inventory.")
	var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
	var result: Dictionary = collect_catch(inventory)
	if not bool(result.get("ok", false)):
		return result
	var item_id: StringName = StringName(str(result.get("item_id", "")))
	var item: ItemDefinition = inventory.get_definition(item_id)
	var item_name: String = item.display_name if item != null else str(item_id)
	result["feedback"] = (
		"%s · caught %s x%d." % [definition.display_name, item_name, int(result.get("added", 0))]
	)
	return result


func collect_catch(
	inventory: InventorySystem,
	item_filter_id: StringName = &"",
	maximum_cargo_units: int = 999,
	mark_state_changed: bool = true
) -> Dictionary:
	if (
		inventory == null
		or not is_instance_valid(inventory)
		or definition == null
		or not is_instance_valid(_island)
		or _island.definition == null
	):
		return _failure("A valid inventory and fishing location are required.")
	if remaining_catches <= 0:
		return {
			"ok": false,
			"status": "source_empty",
			"error": "The fishing spot is replenishing; no catch is available."
		}
	if maximum_cargo_units < 1:
		return {"ok": false, "status": "cargo_full", "error": "The device cargo is full."}
	var loot: Dictionary = definition.select_loot(next_catch_ordinal, _island.definition.seed)
	if loot.is_empty():
		return _failure("The fishing location has no valid loot entry.")
	var item_id: StringName = StringName(str(loot.get("item_id", "")))
	var quantity: int = int(loot.get("quantity", 0))
	if item_filter_id != &"" and item_id != item_filter_id:
		return {
			"ok": false,
			"status": "filter_mismatch",
			"error": "The next catch does not match this device's item filter.",
		}
	if quantity < 1 or quantity > maximum_cargo_units:
		return _failure("The catch exceeds the device cargo capacity.")
	var transfer: Dictionary = inventory.transact(
		[], [{"item_id": item_id, "quantity": quantity}], true
	)
	if not bool(transfer.get("ok", false)):
		return {
			"ok": false,
			"status": "inventory_full",
			"error": "Inventory or cargo is full; this catch remains available.",
		}
	transfer = inventory.transact([], [{"item_id": item_id, "quantity": quantity}])
	if not bool(transfer.get("ok", false)):
		return _failure("The catch could not be committed to inventory.")
	remaining_catches -= 1
	next_catch_ordinal += 1
	if remaining_catches >= definition.stock_capacity:
		regeneration_elapsed = 0.0
	if mark_state_changed:
		_island.mark_runtime_state_changed()
	return {
		"ok": true,
		"spot_id": str(stable_id),
		"location_id": str(definition.location_id),
		"item_id": str(item_id),
		"quantity": quantity,
		"added": quantity,
		"remaining_catches": remaining_catches,
		"catch_ordinal": next_catch_ordinal - 1,
	}


func advance_time(seconds: float) -> bool:
	if (
		definition == null
		or not is_finite(seconds)
		or seconds <= 0.0
		or remaining_catches >= definition.stock_capacity
	):
		return false
	var previous_catches: int = remaining_catches
	var previous_elapsed: float = regeneration_elapsed
	regeneration_elapsed += seconds
	while (
		regeneration_elapsed >= definition.seconds_per_regenerated_catch
		and remaining_catches < definition.stock_capacity
	):
		regeneration_elapsed -= definition.seconds_per_regenerated_catch
		remaining_catches += 1
	if remaining_catches >= definition.stock_capacity:
		regeneration_elapsed = 0.0
	return (
		remaining_catches != previous_catches
		or not is_equal_approx(regeneration_elapsed, previous_elapsed)
	)


func reset_to_defaults() -> void:
	if definition == null:
		return
	remaining_catches = definition.initial_stock
	regeneration_elapsed = 0.0
	next_catch_ordinal = 1


func serialize_state() -> Dictionary:
	return {
		"schema_version": FISHING_SPOT_STATE_VERSION,
		"spot_id": str(stable_id),
		"remaining_catches": remaining_catches,
		"regeneration_elapsed": regeneration_elapsed,
		"next_catch_ordinal": next_catch_ordinal,
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.size() != 5 or definition == null:
		return false
	var raw_catches: Variant = state.get("remaining_catches", null)
	var raw_elapsed: Variant = state.get("regeneration_elapsed", null)
	var raw_ordinal: Variant = state.get("next_catch_ordinal", null)
	return (
		_is_integer_number(state.get("schema_version", null))
		and int(state["schema_version"]) == FISHING_SPOT_STATE_VERSION
		and typeof(state.get("spot_id", null)) == TYPE_STRING
		and StringName(state["spot_id"]) == stable_id
		and _is_integer_number(raw_catches)
		and int(raw_catches) >= 0
		and int(raw_catches) <= definition.stock_capacity
		and _is_number(raw_elapsed)
		and float(raw_elapsed) >= 0.0
		and float(raw_elapsed) < definition.seconds_per_regenerated_catch
		and (int(raw_catches) < definition.stock_capacity or float(raw_elapsed) == 0.0)
		and _is_integer_number(raw_ordinal)
		and int(raw_ordinal) >= 1
		and int(raw_ordinal) <= 9000000000000000
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	remaining_catches = int(state["remaining_catches"])
	regeneration_elapsed = float(state["regeneration_elapsed"])
	next_catch_ordinal = int(state["next_catch_ordinal"])
	return true


func _build_visual_and_interaction() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "OriginalFishingPool"
	add_child(_visual_root)
	var water := MeshInstance3D.new()
	water.name = "PoolWater"
	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = 1.6
	water_mesh.bottom_radius = 1.45
	water_mesh.height = 0.12
	water_mesh.radial_segments = 20
	water.mesh = water_mesh
	water.position.y = 0.12
	var water_material := StandardMaterial3D.new()
	water_material.albedo_color = Color(0.14, 0.47, 0.58, 0.82)
	water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_material.roughness = 0.24
	water_material.metallic = 0.08
	water.material_override = water_material
	_visual_root.add_child(water)
	var rim := MeshInstance3D.new()
	rim.name = "StonePoolRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 1.47
	rim_mesh.outer_radius = 1.67
	rim_mesh.rings = 8
	rim_mesh.ring_segments = 24
	rim.mesh = rim_mesh
	rim.position.y = 0.15
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = Color(0.37, 0.43, 0.38, 1.0)
	rim_material.roughness = 0.96
	rim.material_override = rim_material
	_visual_root.add_child(rim)
	_interaction_area = Area3D.new()
	_interaction_area.name = "FishingInteractionArea"
	_interaction_area.collision_layer = 1
	_interaction_area.collision_mask = 0
	_interaction_area.monitoring = false
	_interaction_area.monitorable = true
	_interaction_area.position.y = 0.7
	add_child(_interaction_area)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.65
	shape.shape = sphere
	_interaction_area.add_child(shape)


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}


func _is_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
