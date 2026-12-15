extends SceneTree

const INVENTORY_SYSTEM_SCRIPT := preload("res://scripts/inventory/inventory_system.gd")
const ITEM_DEFINITION_SCRIPT := preload("res://scripts/inventory/item_definition.gd")

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_resource_definitions_load()
	_test_add_remove_and_metadata()
	_test_move_split_merge_and_swap()
	_test_transfer_is_atomic()
	_test_equipment_and_capacity_rollback()
	_test_serialization_and_restore_validation()
	if _failures == 0:
		print("InventorySystem tests passed.")
	else:
		push_error("InventorySystem tests failed: %d" % _failures)
	quit(_failures)


func _test_resource_definitions_load() -> void:
	var fiber: ItemDefinition = load("res://data/items/plant_fiber.tres") as ItemDefinition
	var wood: ItemDefinition = load("res://data/items/wood.tres") as ItemDefinition
	_check(fiber != null and fiber.is_valid(), "plant fiber resource loads and validates")
	_check(wood != null and wood.is_valid(), "wood resource loads and validates")
	_check(
		fiber != null and fiber.max_stack_size == 99,
		"plant fiber resource keeps its configured stack limit"
	)
	var inventory: InventorySystem = INVENTORY_SYSTEM_SCRIPT.new()
	inventory.owner_id = &"player.resource-test"
	inventory.definition_paths = PackedStringArray(
		["res://data/items/plant_fiber.tres", "res://data/items/wood.tres"]
	)
	root.add_child(inventory)
	_check(
		inventory.get_definition(&"solarworld.material.wood") != null,
		"definition paths register resources when the inventory enters the tree"
	)


func _test_add_remove_and_metadata() -> void:
	var fiber: ItemDefinition = _new_definition(&"test.material.fiber", 5)
	var wood: ItemDefinition = _new_definition(&"test.material.wood", 4)
	var inventory: InventorySystem = _new_inventory(&"player.inventory-test", 2, [fiber, wood])
	var first_add: Dictionary = inventory.add_item(fiber.item_id, 4)
	var second_add: Dictionary = inventory.add_item(fiber.item_id, 4)
	var partial_add: Dictionary = inventory.add_item(fiber.item_id, 5)
	_check(bool(first_add.get("complete", false)), "first stack is added completely")
	_check(
		bool(second_add.get("complete", false)), "items fill an existing stack before a new slot"
	)
	_check(
		int(partial_add.get("added", 0)) == 2 and int(partial_add.get("remainder", 0)) == 3,
		"inventory reports partial additions without exceeding stack limits"
	)
	_check(inventory.get_item_count(fiber.item_id) == 10, "stacked item count is exact")
	_check(
		(
			int(inventory.get_slot(0).get("quantity", 0)) == 5
			and int(inventory.get_slot(1).get("quantity", 0)) == 5
		),
		"each stack remains within the item definition limit"
	)
	_check(
		not bool(inventory.add_item(fiber.item_id, 0).get("ok", false)), "zero quantity is rejected"
	)
	_check(
		not bool(inventory.add_item(&"test.unknown", 1).get("ok", false)),
		"unregistered item IDs are rejected"
	)

	var tagged: InventorySystem = _new_inventory(&"player.metadata-test", 4, [fiber])
	var fine: Dictionary = {"grade": "fine"}
	var coarse: Dictionary = {"grade": "coarse"}
	tagged.add_item(fiber.item_id, 3, fine)
	tagged.add_item(fiber.item_id, 2, coarse)
	_check(
		tagged.get_item_count(fiber.item_id, fine) == 3,
		"metadata distinguishes otherwise identical item stacks"
	)
	var rejected_remove: Dictionary = tagged.remove_item(fiber.item_id, 4, fine)
	_check(not bool(rejected_remove.get("ok", false)), "over-removal is rejected")
	_check(
		tagged.get_item_count(fiber.item_id, fine) == 3,
		"failed removal leaves every matching stack unchanged"
	)
	var successful_remove: Dictionary = tagged.remove_item(fiber.item_id, 2, fine)
	_check(
		(
			bool(successful_remove.get("ok", false))
			and tagged.get_item_count(fiber.item_id, fine) == 1
		),
		"valid removal updates only the selected metadata stack"
	)


func _test_move_split_merge_and_swap() -> void:
	var fiber: ItemDefinition = _new_definition(&"test.move.fiber", 5)
	var wood: ItemDefinition = _new_definition(&"test.move.wood", 4)
	var inventory: InventorySystem = _new_inventory(&"player.move-test", 3, [fiber, wood])
	inventory.add_item(fiber.item_id, 4)
	inventory.add_item(wood.item_id, 3)
	var split: Dictionary = inventory.move_slot(0, 2, 2)
	_check(bool(split.get("ok", false)), "partial stack move succeeds")
	_check(
		(
			int(inventory.get_slot(0).get("quantity", 0)) == 2
			and int(inventory.get_slot(2).get("quantity", 0)) == 2
		),
		"partial move conserves the item count"
	)
	var incompatible_partial: Dictionary = inventory.move_slot(2, 1, 1)
	_check(
		not bool(incompatible_partial.get("ok", false)),
		"partial move cannot overwrite a different item stack"
	)
	var merged: Dictionary = inventory.move_slot(0, 2)
	_check(bool(merged.get("ok", false)), "matching stacks merge within the stack limit")
	_check(
		int(inventory.get_slot(2).get("quantity", 0)) == 4 and inventory.get_slot(0).is_empty(),
		"merge empties the source and conserves quantity"
	)
	var swapped: Dictionary = inventory.move_slot(2, 1)
	_check(bool(swapped.get("ok", false)), "full-stack move swaps unlike stacks")
	_check(
		(
			StringName(str(inventory.get_slot(2).get("item_id", ""))) == wood.item_id
			and StringName(str(inventory.get_slot(1).get("item_id", ""))) == fiber.item_id
		),
		"stack swap preserves both item identities"
	)


func _test_transfer_is_atomic() -> void:
	var fiber: ItemDefinition = _new_definition(&"test.transfer.fiber", 5)
	var wood: ItemDefinition = _new_definition(&"test.transfer.wood", 4)
	var source: InventorySystem = _new_inventory(&"player.source", 1, [fiber, wood])
	var target: InventorySystem = _new_inventory(&"player.target", 1, [fiber, wood])
	source.add_item(fiber.item_id, 5)
	target.add_item(fiber.item_id, 4)
	var partial: Dictionary = source.transfer_to(target, 0, 3)
	_check(
		(
			bool(partial.get("ok", false))
			and int(partial.get("transferred", 0)) == 1
			and int(partial.get("remainder", 0)) == 2
		),
		"transfer moves only the capacity available in the target"
	)
	_check(
		source.get_item_count(fiber.item_id) == 4 and target.get_item_count(fiber.item_id) == 5,
		"partial transfer conserves the total owned count"
	)
	var full_target: Dictionary = source.transfer_to(target, 0, 1)
	_check(not bool(full_target.get("ok", false)), "full target rejects further transfer")
	_check(source.get_item_count(fiber.item_id) == 4, "failed transfer leaves source unchanged")
	var same_inventory: Dictionary = source.transfer_to(source, 0, 1)
	_check(not bool(same_inventory.get("ok", false)), "self-transfer is rejected")
	_check(
		source.get_slot_count() == 1 and target.get_slot_count() == 1,
		"inventories remain independently sized and owner-bound"
	)


func _test_equipment_and_capacity_rollback() -> void:
	var hammer: ItemDefinition = _new_definition(&"test.equipment.hammer", 1, &"hand")
	var trowel: ItemDefinition = _new_definition(&"test.equipment.trowel", 1, &"hand")
	var ring: ItemDefinition = _new_definition(&"test.equipment.ring", 2, &"hand")
	var wood: ItemDefinition = _new_definition(&"test.equipment.wood", 4)
	var inventory: InventorySystem = _new_inventory(
		&"player.equipment-test", 2, [hammer, trowel, ring, wood]
	)
	inventory.add_item(hammer.item_id, 1)
	inventory.add_item(trowel.item_id, 1)
	var equipped: Dictionary = inventory.equip_item(0, &"hand")
	_check(bool(equipped.get("ok", false)), "compatible item equips")
	_check(
		StringName(str(inventory.get_equipped(&"hand").get("item_id", ""))) == hammer.item_id,
		"equipment slot reports the equipped item"
	)
	_check(
		not bool(inventory.equip_item(1, &"head").get("ok", false)),
		"incompatible equipment slot is rejected"
	)
	_check(
		not bool(inventory.equip_item(1, &"").get("ok", false)),
		"empty equipment slot IDs are rejected for a valid source item"
	)
	_check(
		(
			inventory.get_total_owned_count(hammer.item_id) == 1
			and inventory.get_item_count(trowel.item_id) == 1
		),
		"invalid equipment slots preserve source and equipped item ownership"
	)
	var replacement: Dictionary = inventory.equip_item(1, &"hand")
	_check(bool(replacement.get("ok", false)), "replacement equips and returns prior equipment")
	_check(
		(
			StringName(str(inventory.get_equipped(&"hand").get("item_id", ""))) == trowel.item_id
			and StringName(str(inventory.get_slot(0).get("item_id", ""))) == hammer.item_id
		),
		"replacement preserves ownership of both equipment items"
	)
	var unequipped: Dictionary = inventory.unequip_item(&"hand")
	_check(bool(unequipped.get("ok", false)), "equipped item can be returned to inventory")
	_check(inventory.get_equipped(&"hand").is_empty(), "unequip clears its equipment slot")

	var full: InventorySystem = _new_inventory(&"player.full-equipment", 2, [hammer, ring, wood])
	full.add_item(hammer.item_id, 1)
	full.equip_item(0, &"hand")
	full.add_item(ring.item_id, 2)
	full.add_item(wood.item_id, 4)
	var failed_replacement: Dictionary = full.equip_item(0, &"hand")
	_check(
		not bool(failed_replacement.get("ok", false)),
		"replacement fails when the old item cannot fit in inventory"
	)
	_check(
		(
			StringName(str(full.get_equipped(&"hand").get("item_id", ""))) == hammer.item_id
			and full.get_item_count(ring.item_id) == 2
			and full.get_item_count(wood.item_id) == 4
		),
		"failed equipment replacement rolls back all inventory state"
	)


func _test_serialization_and_restore_validation() -> void:
	var fiber: ItemDefinition = _new_definition(&"test.save.fiber", 8)
	var tool: ItemDefinition = _new_definition(&"test.save.tool", 1, &"hand")
	var source: InventorySystem = _new_inventory(&"player.save-test", 3, [fiber, tool])
	source.add_item(fiber.item_id, 5, {"quality": "fine"})
	source.add_item(tool.item_id, 1)
	source.equip_item(1, &"hand")
	var saved: Dictionary = source.serialize_state()
	var restored: InventorySystem = _new_inventory(&"player.save-test", 1, [fiber, tool])
	var result: Dictionary = restored.restore_state(saved)
	_check(bool(result.get("ok", false)), "valid saved inventory restores")
	_check(
		restored.get_item_count(fiber.item_id, {"quality": "fine"}) == 5,
		"restore preserves item metadata and quantity"
	)
	_check(
		StringName(str(restored.get_equipped(&"hand").get("item_id", ""))) == tool.item_id,
		"restore preserves equipment state"
	)
	_check(restored.get_slot_count() == 3, "restore preserves saved capacity")

	var wrong_owner: InventorySystem = _new_inventory(&"player.other", 2, [fiber, tool])
	var rejected_owner: Dictionary = wrong_owner.restore_state(saved)
	_check(not bool(rejected_owner.get("ok", false)), "restore rejects another inventory owner")
	_check(
		wrong_owner.get_item_count(fiber.item_id) == 0, "owner mismatch does not mutate inventory"
	)
	var corrupted: Dictionary = saved.duplicate(true)
	corrupted["slots"][0]["quantity"] = 0
	var rejected_stack: Dictionary = restored.restore_state(corrupted)
	_check(not bool(rejected_stack.get("ok", false)), "invalid saved stack is rejected")
	_check(
		restored.get_item_count(fiber.item_id, {"quality": "fine"}) == 5,
		"invalid restore is atomic and preserves current state"
	)
	var fractional: Dictionary = saved.duplicate(true)
	fractional["slots"][0]["quantity"] = 1.5
	var rejected_fraction: Dictionary = restored.restore_state(fractional)
	_check(
		not bool(rejected_fraction.get("ok", false)),
		"fractional item quantities are rejected instead of truncated"
	)
	var malformed_version: Dictionary = saved.duplicate(true)
	malformed_version["schema_version"] = "1"
	_check(
		not restored.can_restore_state(malformed_version),
		"invalid inventory payload fails the non-mutating preflight check"
	)
	var rejected_version: Dictionary = restored.restore_state(malformed_version)
	_check(
		not bool(rejected_version.get("ok", false)),
		"schema versions must use the serialized integer type"
	)
	_check(
		restored.get_item_count(fiber.item_id, {"quality": "fine"}) == 5,
		"malformed snapshots never mutate a previously restored inventory"
	)
	restored.reset_to_defaults()
	_check(
		(
			restored.get_slot_count() == 1
			and restored.get_item_count(fiber.item_id, {"quality": "fine"}) == 0
			and restored.get_equipped(&"hand").is_empty()
		),
		"legacy-save reset clears items and equipment at configured starting capacity"
	)


func _new_definition(
	item_id: StringName, max_stack_size: int, equipment_slot: StringName = &""
) -> ItemDefinition:
	var definition: ItemDefinition = ITEM_DEFINITION_SCRIPT.new()
	definition.item_id = item_id
	definition.display_name = str(item_id)
	definition.category = &"test"
	definition.max_stack_size = max_stack_size
	definition.equipment_slot = equipment_slot
	return definition


func _new_inventory(
	id: StringName, slot_count: int, definitions: Array[ItemDefinition]
) -> InventorySystem:
	var inventory: InventorySystem = INVENTORY_SYSTEM_SCRIPT.new()
	inventory.owner_id = id
	inventory.starting_slots = slot_count
	for definition in definitions:
		inventory.register_definition(definition)
	root.add_child(inventory)
	return inventory


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
