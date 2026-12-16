class_name AutomationStorage
extends Node

const AUTOMATION_STORAGE_STATE_VERSION: int = 1
const STORAGE_ITEM_PATHS: Array[String] = [
	"res://data/items/plant_fiber.tres",
	"res://data/items/wood.tres",
	"res://data/items/stone.tres",
	"res://data/items/fiber_cord.tres",
	"res://data/items/timber_plank.tres",
	"res://data/items/conductive_coil.tres",
	"res://data/items/sunbean_seed.tres",
	"res://data/items/cloudroot_seed.tres",
	"res://data/items/sunbean_pod.tres",
	"res://data/items/cloudroot_bulb.tres",
	"res://data/items/rainwater_flask.tres",
	"res://data/items/watering_can.tres",
	"res://data/items/sunspore_truffle.tres",
	"res://data/items/forager_meal.tres",
	"res://data/items/sunscale_fish.tres",
	"res://data/items/glassfin.tres",
	"res://data/items/cloudfin.tres",
	"res://data/items/tide_fiber.tres",
]

var structure_id: StringName = &""
var inventory: InventorySystem


func configure(stable_structure_id: StringName) -> bool:
	if str(stable_structure_id).strip_edges().is_empty() or inventory != null:
		return false
	structure_id = stable_structure_id
	inventory = InventorySystem.new()
	inventory.name = "Inventory"
	inventory.owner_id = StringName("%s.storage" % str(structure_id))
	inventory.starting_slots = 24
	inventory.definition_paths = PackedStringArray(STORAGE_ITEM_PATHS)
	add_child(inventory)
	return true


func _ready() -> void:
	if str(structure_id).is_empty() or inventory == null:
		push_error("AutomationStorage requires a stable structure ID and inventory.")


func serialize_state() -> Dictionary:
	return {
		"schema_version": AUTOMATION_STORAGE_STATE_VERSION,
		"structure_id": str(structure_id),
		"inventory": inventory.serialize_state() if is_instance_valid(inventory) else {},
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.size() != 3 or not is_instance_valid(inventory):
		return false
	return (
		RuntimeValueValidator.is_integer(state.get("schema_version", null))
		and int(state["schema_version"]) == AUTOMATION_STORAGE_STATE_VERSION
		and typeof(state.get("structure_id", null)) == TYPE_STRING
		and StringName(state["structure_id"]) == structure_id
		and inventory.can_restore_state(state.get("inventory", null), true)
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	return bool(inventory.restore_state(state["inventory"], true).get("ok", false))


func reset_to_defaults() -> void:
	if is_instance_valid(inventory):
		inventory.reset_to_defaults()


func get_item_total() -> int:
	if not is_instance_valid(inventory):
		return 0
	var total: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			total += int(stack.get("quantity", 0))
	return total
