class_name FarmStorageContainer
extends Interactable

const STORAGE_STATE_VERSION: int = 1
const STORAGE_ITEM_PATHS: Array[String] = [
	"res://data/items/plant_fiber.tres",
	"res://data/items/sunbean_seed.tres",
	"res://data/items/cloudroot_seed.tres",
	"res://data/items/sunbean_pod.tres",
	"res://data/items/cloudroot_bulb.tres",
	"res://data/items/rainwater_flask.tres",
	"res://data/items/watering_can.tres",
	"res://data/items/sunspore_truffle.tres",
	"res://data/items/forager_meal.tres",
]

@export var container_id: StringName = &""

var inventory: InventorySystem
var _island: IslandScene
var _interaction_area: Area3D


func configure(island: IslandScene, stable_container_id: StringName) -> bool:
	if island == null or str(stable_container_id).strip_edges().is_empty():
		return false
	_island = island
	container_id = stable_container_id
	inventory = InventorySystem.new()
	inventory.name = "Inventory"
	inventory.owner_id = StringName("%s.inventory" % str(container_id))
	inventory.starting_slots = 16
	inventory.definition_paths = PackedStringArray(STORAGE_ITEM_PATHS)
	add_child(inventory)
	return true


func _ready() -> void:
	if str(container_id).is_empty() or not is_instance_valid(_island) or inventory == null:
		push_error("FarmStorageContainer requires a stable ID, island, and inventory.")
		return
	inventory.inventory_changed.connect(_on_inventory_changed)
	_build_storage_visual()


func is_interaction_available(actor: Node) -> bool:
	return (
		is_instance_valid(actor)
		and actor is Node3D
		and actor.get_node_or_null("Inventory") is InventorySystem
		and (actor as Node3D).global_position.distance_to(global_position) <= 4.5
	)


func get_interaction_prompt(_actor: Node) -> String:
	return "Open Farm Basket"


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "A player inventory is required to use the farm basket."}
	if actor.global_position.distance_to(global_position) > 4.5:
		return {"ok": false, "error": "Move closer to the farm basket."}
	return {
		"ok": true,
		"container_id": str(container_id),
		"feedback": "Farm basket opened. Use Store/Take in the Farm panel.",
	}


func serialize_state() -> Dictionary:
	return {
		"schema_version": STORAGE_STATE_VERSION,
		"container_id": str(container_id),
		"inventory": inventory.serialize_state(),
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.size() != 3 or inventory == null:
		return false
	return (
		_is_integer_number(state.get("schema_version", null))
		and int(state["schema_version"]) == STORAGE_STATE_VERSION
		and typeof(state.get("container_id", null)) == TYPE_STRING
		and StringName(state["container_id"]) == container_id
		and inventory.can_restore_state(state.get("inventory", null), true)
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	return bool(inventory.restore_state(state["inventory"], true).get("ok", false))


func is_actor_near(actor: Node, maximum_distance: float = 4.5) -> bool:
	return (
		is_instance_valid(actor)
		and is_instance_valid(self)
		and actor.global_position.distance_to(global_position) <= maximum_distance
	)


func _on_inventory_changed(_owner_id: StringName, _revision: int) -> void:
	if is_instance_valid(_island):
		_island.mark_runtime_state_changed()


func _build_storage_visual() -> void:
	var visual := Node3D.new()
	visual.name = "FarmBasketVisual"
	add_child(visual)
	var wood_material := StandardMaterial3D.new()
	wood_material.albedo_color = Color(0.47, 0.33, 0.21, 1.0)
	wood_material.roughness = 0.96
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color(0.30, 0.22, 0.15, 1.0)
	frame_material.roughness = 1.0
	var box := BoxMesh.new()
	box.size = Vector3(1.05, 0.72, 0.78)
	_add_mesh(visual, "ProduceBasket", box, wood_material, Vector3(0.0, 0.38, 0.0))
	for index in range(4):
		var slat := BoxMesh.new()
		slat.size = Vector3(0.06, 0.82, 0.87)
		var x: float = -0.46 + float(index) * 0.30
		_add_mesh(visual, "BasketSlat%d" % index, slat, frame_material, Vector3(x, 0.39, 0.0))
	var lid := BoxMesh.new()
	lid.size = Vector3(1.12, 0.08, 0.86)
	_add_mesh(visual, "BasketRim", lid, frame_material, Vector3(0.0, 0.79, 0.0))
	_interaction_area = Area3D.new()
	_interaction_area.name = "BasketInteractionArea"
	_interaction_area.collision_layer = 1
	_interaction_area.collision_mask = 0
	_interaction_area.monitoring = false
	_interaction_area.monitorable = true
	_interaction_area.position.y = 0.55
	add_child(_interaction_area)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.9
	shape.shape = sphere
	_interaction_area.add_child(shape)


func _add_mesh(
	parent: Node3D, node_name: String, mesh: Mesh, material: Material, local_position: Vector3
) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	parent.add_child(instance)


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
