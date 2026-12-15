class_name FarmAnimal
extends Interactable

const ANIMAL_STATE_VERSION: int = 1
const MAX_COUNTER: int = 9000000000000000

@export var animal_id: StringName = &""
@export var definition: AnimalDefinition

var hunger: float = 58.0
var condition: float = 74.0
var trust: float = 0.0
var forage_elapsed: float = 0.0
var pending_resource_quantity: int = 0
var discovery_count: int = 0
var collected_resource_count: int = 0
var interaction_count: int = 0
var feed_count: int = 0
var wander_step: int = 0
var wander_elapsed: float = 0.0
var movement_state: StringName = &"idle"
var last_interaction: StringName = &"none"

var _island: IslandScene
var _farm_runtime: IslandFarmRuntime
var _visual_root: Node3D
var _interaction_area: Area3D
var _wander_target: Vector2 = Vector2.ZERO


func configure(
	animal_definition: AnimalDefinition,
	stable_animal_id: StringName,
	island: IslandScene,
	local_position: Vector3
) -> bool:
	var farm_runtime: IslandFarmRuntime = island.get_farm_runtime() if island != null else null
	if (
		animal_definition == null
		or not animal_definition.is_valid()
		or island == null
		or farm_runtime == null
		or not farm_runtime.is_valid_animal_id(str(stable_animal_id))
		or not is_finite(local_position.x)
		or not is_finite(local_position.y)
		or not is_finite(local_position.z)
		or not farm_runtime.is_animal_position_valid(
			Vector2(local_position.x, local_position.z), stable_animal_id
		)
		or (
			absf(local_position.y - island.get_surface_height(local_position.x, local_position.z))
			> 0.2
		)
	):
		return false
	definition = animal_definition
	animal_id = stable_animal_id
	_island = island
	_farm_runtime = farm_runtime
	position = local_position
	_wander_target = Vector2(local_position.x, local_position.z)
	return true


func _ready() -> void:
	add_to_group("farm_animals")
	if (
		definition == null
		or not definition.is_valid()
		or not is_instance_valid(_island)
		or not is_instance_valid(_farm_runtime)
		or not _farm_runtime.is_valid_animal_id(str(animal_id))
	):
		push_error("FarmAnimal requires a validated species, stable ID, and owning island.")
		return
	_build_original_visual()


func is_interaction_available(actor: Node) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(_island):
		return false
	return (
		actor.get_node_or_null("Inventory") is InventorySystem
		and actor is Node3D
		and (actor as Node3D).global_position.distance_to(global_position) <= 4.0
	)


func get_interaction_prompt(actor: Node) -> String:
	if pending_resource_quantity > 0:
		var output_name: String = _item_name_for_actor(actor, definition.foraged_item_id)
		return "Collect %s x%d" % [output_name, pending_resource_quantity]
	if hunger < 80.0:
		var feed_name: String = _item_name_for_actor(actor, definition.feed_item_id)
		var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
		if inventory != null and inventory.get_item_count(definition.feed_item_id) > 0:
			return "Feed %s · %s" % [definition.display_name, feed_name]
		return "%s needs %s" % [definition.display_name, feed_name]
	return "Check %s · %s" % [definition.display_name, _condition_label()]


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "This animal interaction is unavailable."}
	var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
	if pending_resource_quantity > 0:
		return _collect_discovered_resource(inventory)
	if hunger < 80.0 and inventory.get_item_count(definition.feed_item_id) > 0:
		var feed_result: Dictionary = inventory.transact(
			[{"item_id": definition.feed_item_id, "quantity": 1}], []
		)
		if not bool(feed_result.get("ok", false)):
			return feed_result
		hunger = minf(100.0, hunger + definition.feed_satiation)
		condition = minf(100.0, condition + definition.condition_recovery_per_feed)
		trust = minf(100.0, trust + definition.trust_per_feed)
		feed_count += 1
		interaction_count += 1
		last_interaction = &"fed"
		movement_state = &"idle"
		_island.mark_runtime_state_changed()
		return {
			"ok": true,
			"animal_id": str(animal_id),
			"fed_item_id": str(definition.feed_item_id),
			"hunger": hunger,
			"condition": condition,
			"trust": trust,
			"feedback":
			(
				"%s ate %s. Condition and trust improved."
				% [definition.display_name, _item_name_for_actor(actor, definition.feed_item_id)]
			),
		}
	interaction_count += 1
	last_interaction = &"checked"
	_island.mark_runtime_state_changed()
	return {
		"ok": true,
		"animal_id": str(animal_id),
		"hunger": hunger,
		"condition": condition,
		"trust": trust,
		"feedback":
		(
			"%s · hunger %d%% · condition %d%% · %s."
			% [
				definition.display_name,
				roundi(hunger),
				roundi(condition),
				_condition_label(),
			]
		),
	}


func simulate(seconds: float, player_world_position: Vector3) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or definition == null:
		return false
	var before_hunger: float = hunger
	var before_condition: float = condition
	var before_forage_elapsed: float = forage_elapsed
	var before_pending: int = pending_resource_quantity
	var before_discoveries: int = discovery_count
	var before_position: Vector3 = position
	var before_state: StringName = movement_state
	var minutes: float = seconds / 60.0
	hunger = maxf(0.0, hunger - definition.hunger_loss_per_minute * minutes)
	if hunger >= 25.0:
		condition = minf(100.0, condition + 0.22 * minutes)
	else:
		condition = maxf(0.0, condition - 2.4 * minutes)
	var distance_to_player: float = global_position.distance_to(player_world_position)
	var simulation_is_near: bool = distance_to_player <= definition.active_simulation_range
	if simulation_is_near:
		_update_wandering(seconds)
	else:
		movement_state = &"idle" if pending_resource_quantity == 0 else &"rooting"
	if simulation_is_near and pending_resource_quantity == 0 and _can_discover_resource():
		forage_elapsed += seconds
		if forage_elapsed >= definition.forage_interval_seconds:
			forage_elapsed = fposmod(forage_elapsed, definition.forage_interval_seconds)
			pending_resource_quantity = definition.foraged_quantity
			discovery_count += 1
			movement_state = &"rooting"
	else:
		forage_elapsed = minf(forage_elapsed, definition.forage_interval_seconds)
	return (
		absf(hunger - before_hunger) > 0.0001
		or absf(condition - before_condition) > 0.0001
		or absf(forage_elapsed - before_forage_elapsed) > 0.0001
		or pending_resource_quantity != before_pending
		or discovery_count != before_discoveries
		or position.distance_squared_to(before_position) > 0.000001
		or movement_state != before_state
	)


func force_resource_discovery() -> bool:
	if pending_resource_quantity > 0 or not _can_discover_resource():
		return false
	pending_resource_quantity = definition.foraged_quantity
	discovery_count += 1
	movement_state = &"rooting"
	last_interaction = &"discovered"
	_island.mark_runtime_state_changed()
	return true


func set_local_position(local_position: Vector3) -> bool:
	if (
		not is_instance_valid(_island)
		or not is_finite(local_position.x)
		or not is_finite(local_position.y)
		or not is_finite(local_position.z)
		or not _farm_runtime.is_animal_position_valid(
			Vector2(local_position.x, local_position.z), animal_id
		)
		or (
			absf(local_position.y - _island.get_surface_height(local_position.x, local_position.z))
			> 0.2
		)
	):
		return false
	position = Vector3(
		local_position.x,
		_island.get_surface_height(local_position.x, local_position.z),
		local_position.z
	)
	_wander_target = Vector2(local_position.x, local_position.z)
	wander_elapsed = 0.0
	_island.mark_runtime_state_changed()
	return true


func serialize_state() -> Dictionary:
	return {
		"schema_version": ANIMAL_STATE_VERSION,
		"animal_id": str(animal_id),
		"species_id": str(definition.species_id),
		"position": [position.x, position.y, position.z],
		"hunger": hunger,
		"condition": condition,
		"trust": trust,
		"forage_elapsed": forage_elapsed,
		"pending_resource_quantity": pending_resource_quantity,
		"discovery_count": discovery_count,
		"collected_resource_count": collected_resource_count,
		"interaction_count": interaction_count,
		"feed_count": feed_count,
		"wander_step": wander_step,
		"wander_elapsed": wander_elapsed,
		"movement_state": str(movement_state),
		"last_interaction": str(last_interaction),
	}


static func is_state_payload_valid(
	state: Variant, expected_animal_id: StringName, expected_definition: AnimalDefinition
) -> bool:
	if not state is Dictionary or state.size() != 17 or expected_definition == null:
		return false
	var raw_position: Variant = state.get("position", null)
	var raw_hunger: Variant = state.get("hunger", null)
	var raw_condition: Variant = state.get("condition", null)
	var raw_trust: Variant = state.get("trust", null)
	var raw_forage: Variant = state.get("forage_elapsed", null)
	var raw_pending: Variant = state.get("pending_resource_quantity", null)
	var raw_wander_elapsed: Variant = state.get("wander_elapsed", null)
	if (
		not _is_integer_number(state.get("schema_version", null))
		or int(state["schema_version"]) != ANIMAL_STATE_VERSION
		or typeof(state.get("animal_id", null)) != TYPE_STRING
		or StringName(state["animal_id"]) != expected_animal_id
		or typeof(state.get("species_id", null)) != TYPE_STRING
		or StringName(state["species_id"]) != expected_definition.species_id
		or not raw_position is Array
		or raw_position.size() != 3
		or not _is_number(raw_position[0])
		or not _is_number(raw_position[1])
		or not _is_number(raw_position[2])
		or not _is_number(raw_hunger)
		or not _is_number(raw_condition)
		or not _is_number(raw_trust)
		or not _is_number(raw_forage)
		or not _is_number(raw_wander_elapsed)
		or not _is_integer_number(raw_pending)
		or typeof(state.get("movement_state", null)) != TYPE_STRING
		or typeof(state.get("last_interaction", null)) != TYPE_STRING
	):
		return false
	for counter_key in [
		"discovery_count",
		"collected_resource_count",
		"interaction_count",
		"feed_count",
		"wander_step"
	]:
		if not _is_integer_number(state.get(counter_key, null)):
			return false
		if int(state[counter_key]) < 0 or int(state[counter_key]) > MAX_COUNTER:
			return false
	return (
		float(raw_hunger) >= 0.0
		and float(raw_hunger) <= 100.0
		and float(raw_condition) >= 0.0
		and float(raw_condition) <= 100.0
		and float(raw_trust) >= 0.0
		and float(raw_trust) <= 100.0
		and float(raw_forage) >= 0.0
		and float(raw_forage) <= expected_definition.forage_interval_seconds
		and int(raw_pending) >= 0
		and int(raw_pending) <= expected_definition.foraged_quantity
		and float(raw_wander_elapsed) >= 0.0
		and float(raw_wander_elapsed) <= 120.0
		and str(state["movement_state"]) in ["idle", "wandering", "rooting"]
		and str(state["last_interaction"]) in ["none", "checked", "fed", "discovered", "collected"]
	)


func can_restore_state(state: Variant) -> bool:
	if (
		definition == null
		or not is_instance_valid(_island)
		or not FarmAnimal.is_state_payload_valid(state, animal_id, definition)
	):
		return false
	var position_data: Array = state["position"]
	var candidate_position := Vector3(
		float(position_data[0]), float(position_data[1]), float(position_data[2])
	)
	return (
		_farm_runtime.is_animal_position_valid(
			Vector2(candidate_position.x, candidate_position.z), animal_id
		)
		and (
			absf(
				(
					candidate_position.y
					- _island.get_surface_height(candidate_position.x, candidate_position.z)
				)
			)
			<= 0.2
		)
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	position = Vector3(
		float(state["position"][0]), float(state["position"][1]), float(state["position"][2])
	)
	hunger = float(state["hunger"])
	condition = float(state["condition"])
	trust = float(state["trust"])
	forage_elapsed = float(state["forage_elapsed"])
	pending_resource_quantity = int(state["pending_resource_quantity"])
	discovery_count = int(state["discovery_count"])
	collected_resource_count = int(state["collected_resource_count"])
	interaction_count = int(state["interaction_count"])
	feed_count = int(state["feed_count"])
	wander_step = int(state["wander_step"])
	wander_elapsed = float(state["wander_elapsed"])
	movement_state = StringName(state["movement_state"])
	last_interaction = StringName(state["last_interaction"])
	_wander_target = Vector2(position.x, position.z)
	return true


func _collect_discovered_resource(inventory: InventorySystem) -> Dictionary:
	if inventory == null or inventory.get_definition(definition.foraged_item_id) == null:
		return {"ok": false, "error": "The animal's resource is not registered in inventory."}
	var requested: int = pending_resource_quantity
	var result: Dictionary = inventory.add_item(definition.foraged_item_id, requested)
	var added: int = int(result.get("added", 0))
	if added <= 0:
		return {
			"ok": false,
			"error": "Inventory has no room; the discovered resource remains with the animal.",
			"feedback": "Pack full. The animal's find is still available.",
		}
	pending_resource_quantity -= added
	collected_resource_count += added
	interaction_count += 1
	last_interaction = &"collected"
	if pending_resource_quantity == 0:
		movement_state = &"idle"
	_island.mark_runtime_state_changed()
	var feedback: String = (
		"Collected %d %s from %s."
		% [
			added,
			_item_name_from_inventory(inventory, definition.foraged_item_id),
			definition.display_name
		]
	)
	if pending_resource_quantity > 0:
		feedback += " %d remain to collect." % pending_resource_quantity
	return {
		"ok": true,
		"animal_id": str(animal_id),
		"item_id": str(definition.foraged_item_id),
		"added": added,
		"remaining": pending_resource_quantity,
		"feedback": feedback,
	}


func _can_discover_resource() -> bool:
	return (
		pending_resource_quantity == 0
		and condition >= definition.minimum_condition_for_forage
		and trust >= definition.minimum_trust_for_forage
		and hunger >= definition.minimum_hunger_for_forage
	)


func _update_wandering(seconds: float) -> void:
	if pending_resource_quantity > 0:
		movement_state = &"rooting"
		return
	wander_elapsed += seconds
	var current := Vector2(position.x, position.z)
	if (
		_wander_target == Vector2.ZERO
		or current.distance_to(_wander_target) < 0.12
		or wander_elapsed >= 4.0
	):
		_choose_wander_target(current)
		wander_elapsed = 0.0
	var offset: Vector2 = _wander_target - current
	if offset.length_squared() <= 0.01:
		movement_state = &"idle"
		return
	var travel: float = minf(offset.length(), definition.wander_speed * seconds)
	var candidate: Vector2 = current + offset.normalized() * travel
	if (
		not _farm_runtime.is_animal_position_valid(candidate, animal_id)
		or not _path_is_clear(current, candidate)
	):
		_wander_target = current
		movement_state = &"idle"
		return
	position = Vector3(
		candidate.x, _island.get_surface_height(candidate.x, candidate.y), candidate.y
	)
	rotation.y = atan2(-offset.x, -offset.y)
	movement_state = &"wandering"


func _path_is_clear(from_local: Vector2, to_local: Vector2) -> bool:
	var world: World3D = _island.get_world_3d()
	if world == null:
		return true
	var from_height: float = _island.get_surface_height(from_local.x, from_local.y) + 0.48
	var to_height: float = _island.get_surface_height(to_local.x, to_local.y) + 0.48
	var from_world: Vector3 = _island.to_global(Vector3(from_local.x, from_height, from_local.y))
	var to_world: Vector3 = _island.to_global(Vector3(to_local.x, to_height, to_local.y))
	var query := PhysicsRayQueryParameters3D.create(from_world, to_world, 1)
	query.collide_with_areas = false
	if is_instance_valid(_interaction_area):
		query.exclude = [_interaction_area.get_rid()]
	return world.direct_space_state.intersect_ray(query).is_empty()


func _choose_wander_target(current: Vector2) -> void:
	var stable_seed: int = absi(str(animal_id).hash())
	var angle_degrees: int = posmod(stable_seed + wander_step * 137, 360)
	var radial_percent: float = float(posmod(wander_step * 47 + 29, 100)) / 100.0
	var radius: float = 1.1 + radial_percent * maxf(0.5, definition.wander_radius - 1.1)
	var angle: float = deg_to_rad(float(angle_degrees))
	var candidate: Vector2 = current + Vector2(cos(angle), sin(angle)) * radius
	wander_step += 1
	_wander_target = (
		candidate if _farm_runtime.is_animal_position_valid(candidate, animal_id) else current
	)


func _condition_label() -> String:
	if condition >= 75.0:
		return "bright-eyed"
	if condition >= 45.0:
		return "settled"
	return "needs care"


func _item_name_for_actor(actor: Node, item_id: StringName) -> String:
	var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
	return _item_name_from_inventory(inventory, item_id)


func _item_name_from_inventory(inventory: InventorySystem, item_id: StringName) -> String:
	var item: ItemDefinition = inventory.get_definition(item_id) if inventory != null else null
	return item.display_name if item != null else str(item_id)


func _build_original_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "MossbackVisual"
	add_child(_visual_root)
	var hide_material := _make_material(Color(0.40, 0.33, 0.27, 1.0))
	var light_hide_material := _make_material(Color(0.53, 0.43, 0.33, 1.0))
	var hoof_material := _make_material(Color(0.20, 0.19, 0.17, 1.0))
	var snout_material := _make_material(Color(0.62, 0.43, 0.37, 1.0))
	var body_mesh := SphereMesh.new()
	body_mesh.radius = 0.72
	body_mesh.height = 1.14
	body_mesh.radial_segments = 10
	body_mesh.rings = 5
	_add_mesh(
		"RoundedBody", body_mesh, hide_material, Vector3(0.0, 0.66, 0.0), Vector3(1.1, 0.78, 1.42)
	)
	var shoulder_mesh := SphereMesh.new()
	shoulder_mesh.radius = 0.50
	shoulder_mesh.height = 0.84
	shoulder_mesh.radial_segments = 9
	shoulder_mesh.rings = 4
	_add_mesh(
		"Shoulder",
		shoulder_mesh,
		light_hide_material,
		Vector3(0.0, 0.78, -0.38),
		Vector3(1.05, 0.88, 1.0)
	)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.39
	head_mesh.height = 0.70
	head_mesh.radial_segments = 9
	head_mesh.rings = 4
	_add_mesh(
		"Head", head_mesh, hide_material, Vector3(0.0, 0.72, -0.84), Vector3(0.95, 0.90, 0.84)
	)
	var snout_mesh := SphereMesh.new()
	snout_mesh.radius = 0.20
	snout_mesh.height = 0.23
	snout_mesh.radial_segments = 8
	snout_mesh.rings = 4
	_add_mesh(
		"Snout", snout_mesh, snout_material, Vector3(0.0, 0.66, -1.18), Vector3(1.0, 0.8, 1.0)
	)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.045
	eye_mesh.height = 0.08
	eye_mesh.radial_segments = 6
	eye_mesh.rings = 3
	var eye_material := _make_material(Color(0.12, 0.12, 0.10, 1.0))
	_add_mesh("EyeLeft", eye_mesh, eye_material, Vector3(-0.30, 0.83, -0.98), Vector3.ONE)
	_add_mesh("EyeRight", eye_mesh, eye_material, Vector3(0.30, 0.83, -0.98), Vector3.ONE)
	var ear_mesh := SphereMesh.new()
	ear_mesh.radius = 0.16
	ear_mesh.height = 0.31
	ear_mesh.radial_segments = 7
	ear_mesh.rings = 3
	_add_mesh(
		"EarLeft",
		ear_mesh,
		light_hide_material,
		Vector3(-0.29, 1.03, -0.73),
		Vector3(0.8, 1.1, 0.52)
	)
	_add_mesh(
		"EarRight",
		ear_mesh,
		light_hide_material,
		Vector3(0.29, 1.03, -0.73),
		Vector3(0.8, 1.1, 0.52)
	)
	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.085
	leg_mesh.bottom_radius = 0.11
	leg_mesh.height = 0.40
	leg_mesh.radial_segments = 6
	for leg_index in range(4):
		var x: float = -0.43 if leg_index < 2 else 0.43
		var z: float = -0.43 if leg_index % 2 == 0 else 0.48
		_add_mesh("Leg%d" % leg_index, leg_mesh, hide_material, Vector3(x, 0.26, z), Vector3.ONE)
		var hoof_mesh := BoxMesh.new()
		hoof_mesh.size = Vector3(0.18, 0.09, 0.16)
		_add_mesh(
			"Hoof%d" % leg_index, hoof_mesh, hoof_material, Vector3(x, 0.075, z - 0.02), Vector3.ONE
		)
	var interaction_shape := SphereShape3D.new()
	interaction_shape.radius = 0.80
	_interaction_area = Area3D.new()
	_interaction_area.name = "AnimalInteractionArea"
	_interaction_area.collision_layer = 1
	_interaction_area.collision_mask = 0
	_interaction_area.monitoring = false
	_interaction_area.monitorable = true
	_interaction_area.position.y = 0.67
	add_child(_interaction_area)
	var shape := CollisionShape3D.new()
	shape.name = "AnimalInteractionShape"
	shape.shape = interaction_shape
	_interaction_area.add_child(shape)


func _add_mesh(
	node_name: String, mesh: Mesh, material: Material, local_position: Vector3, scale: Vector3
) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	instance.scale = scale
	_visual_root.add_child(instance)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.98
	return material


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


static func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= MAX_COUNTER and floorf(number) == number
