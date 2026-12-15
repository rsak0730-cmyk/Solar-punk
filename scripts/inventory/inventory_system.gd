class_name InventorySystem
extends Node

signal inventory_changed(owner_id: StringName, revision: int)
signal operation_rejected(owner_id: StringName, reason: String)

const SAVE_SCHEMA_VERSION: int = 1
const MAX_SLOT_COUNT: int = 200
const MAX_METADATA_DEPTH: int = 32

@export var owner_id: StringName = &"player.local.1"
@export_range(1, MAX_SLOT_COUNT, 1) var starting_slots: int = 24
@export var definition_paths: PackedStringArray = PackedStringArray()

var _slots: Array[Dictionary] = []
var _definitions: Dictionary = {}
var _equipment: Dictionary = {}
var _revision: int = 0
var _default_slot_capacity: int = 24
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()
	for definition_path in definition_paths:
		var definition: ItemDefinition = load(definition_path) as ItemDefinition
		if definition == null:
			push_error("Inventory item definition could not be loaded: %s" % definition_path)
			continue
		if not register_definition(definition):
			push_error("Inventory item definition is invalid or duplicated: %s" % definition_path)


func register_definition(definition: ItemDefinition) -> bool:
	if definition == null or not definition.is_valid():
		return false
	var existing: ItemDefinition = _definitions.get(definition.item_id) as ItemDefinition
	if existing != null:
		return existing == definition
	_definitions[definition.item_id] = definition
	return true


func get_definition(item_id: StringName) -> ItemDefinition:
	return _definitions.get(item_id) as ItemDefinition


func get_slot_count() -> int:
	_ensure_initialized()
	return _slots.size()


func get_revision() -> int:
	return _revision


func get_slot(index: int) -> Dictionary:
	_ensure_initialized()
	if not _is_valid_slot(index):
		return {}
	return _slots[index].duplicate(true)


func get_all_slots() -> Array[Dictionary]:
	_ensure_initialized()
	var result: Array[Dictionary] = []
	for slot in _slots:
		result.append(slot.duplicate(true))
	return result


func get_equipped(equipment_slot: StringName) -> Dictionary:
	return _equipment.get(equipment_slot, {}).duplicate(true)


func get_equipment_slots() -> Array[StringName]:
	var result: Array[StringName] = []
	for equipment_slot in _equipment:
		result.append(equipment_slot)
	return result


func get_item_count(item_id: StringName, metadata: Dictionary = {}) -> int:
	_ensure_initialized()
	if get_definition(item_id) == null or not _is_json_value(metadata, 0):
		return 0
	var total: int = 0
	for slot in _slots:
		if _stack_matches(slot, item_id, metadata):
			total += int(slot["quantity"])
	return total


func get_total_owned_count(item_id: StringName, metadata: Dictionary = {}) -> int:
	var total: int = get_item_count(item_id, metadata)
	for stack in _equipment.values():
		if _stack_matches(stack, item_id, metadata):
			total += int(stack["quantity"])
	return total


func can_add_item(item_id: StringName, quantity: int, metadata: Dictionary = {}) -> bool:
	_ensure_initialized()
	if quantity < 1 or not _is_json_value(metadata, 0):
		return false
	var plan: Dictionary = _plan_add(item_id, quantity, metadata)
	return bool(plan.get("ok", false)) and int(plan.get("remainder", quantity)) == 0


func add_item(item_id: StringName, quantity: int, metadata: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	if quantity < 1:
		return _failure("Quantity must be positive.")
	if not _is_json_value(metadata, 0):
		return _failure("Item metadata must contain JSON-compatible values and string keys.")
	var plan: Dictionary = _plan_add(item_id, quantity, metadata)
	if not bool(plan.get("ok", false)):
		return _failure(str(plan.get("error", "Item could not be added.")))
	var added: int = int(plan["added"])
	if added > 0:
		_apply_slot_plan(plan["changes"])
		_mark_changed()
	return {
		"ok": added > 0,
		"complete": int(plan["remainder"]) == 0,
		"requested": quantity,
		"added": added,
		"remainder": int(plan["remainder"]),
	}


func transact(removals: Array, additions: Array, validate_only: bool = false) -> Dictionary:
	_ensure_initialized()
	var plan: Dictionary = _build_transaction_plan(removals, additions)
	if not bool(plan.get("ok", false)):
		return _failure(str(plan.get("error", "Inventory transaction is invalid.")))
	if validate_only:
		return {
			"ok": true,
			"removed": int(plan["removed"]),
			"added": int(plan["added"]),
		}
	_slots = plan["slots"]
	_mark_changed()
	return {
		"ok": true,
		"removed": int(plan["removed"]),
		"added": int(plan["added"]),
		"revision": _revision,
	}


func remove_item(
	item_id: StringName, quantity: int, metadata: Dictionary = {}, source_slot: int = -1
) -> Dictionary:
	_ensure_initialized()
	if quantity < 1:
		return _failure("Quantity must be positive.")
	if source_slot < -1 or (source_slot >= 0 and not _is_valid_slot(source_slot)):
		return _failure("Source slot is outside this inventory.")
	if not _is_json_value(metadata, 0):
		return _failure("Item metadata is invalid.")
	if get_definition(item_id) == null:
		return _failure("Item definition is not registered.")
	var available: int = 0
	for index in range(_slots.size()):
		if source_slot >= 0 and index != source_slot:
			continue
		if _stack_matches(_slots[index], item_id, metadata):
			available += int(_slots[index]["quantity"])
	if available < quantity:
		return _failure("Not enough matching items are present; inventory was not changed.")
	var remaining: int = quantity
	for index in range(_slots.size()):
		if source_slot >= 0 and index != source_slot:
			continue
		if not _stack_matches(_slots[index], item_id, metadata):
			continue
		var removed: int = mini(remaining, int(_slots[index]["quantity"]))
		_decrement_slot(index, removed)
		remaining -= removed
		if remaining == 0:
			break
	_mark_changed()
	return {"ok": true, "removed": quantity, "remainder": 0}


func remove_from_slot(slot_index: int, quantity: int) -> Dictionary:
	_ensure_initialized()
	if not _is_valid_slot(slot_index) or _slots[slot_index].is_empty():
		return _failure("Source slot is empty or invalid.")
	var stack: Dictionary = _slots[slot_index]
	return remove_item(StringName(str(stack["item_id"])), quantity, stack["metadata"], slot_index)


func move_slot(source_index: int, destination_index: int, quantity: int = -1) -> Dictionary:
	_ensure_initialized()
	if not _is_valid_slot(source_index) or not _is_valid_slot(destination_index):
		return _failure("Source or destination slot is invalid.")
	if source_index == destination_index:
		return _failure("Source and destination slots must differ.")
	if _slots[source_index].is_empty():
		return _failure("Source slot is empty.")
	var source: Dictionary = _slots[source_index].duplicate(true)
	var source_quantity: int = int(source["quantity"])
	var amount: int = source_quantity if quantity == -1 else quantity
	if amount < 1 or amount > source_quantity:
		return _failure("Move quantity is outside the source stack.")
	var destination: Dictionary = _slots[destination_index]
	if destination.is_empty():
		var definition: ItemDefinition = get_definition(StringName(str(source["item_id"])))
		if definition == null or amount > definition.max_stack_size:
			return _failure("Moved stack exceeds its item limit.")
		_slots[destination_index] = _make_stack(
			StringName(str(source["item_id"])), amount, source["metadata"]
		)
		_decrement_slot(source_index, amount)
	elif _stack_matches(destination, StringName(str(source["item_id"])), source["metadata"]):
		var definition: ItemDefinition = get_definition(StringName(str(source["item_id"])))
		var destination_quantity: int = int(destination["quantity"])
		if definition == null or destination_quantity + amount > definition.max_stack_size:
			return _failure("Destination stack has insufficient capacity.")
		_slots[destination_index]["quantity"] = destination_quantity + amount
		_decrement_slot(source_index, amount)
	elif amount == source_quantity:
		_slots[source_index] = destination.duplicate(true)
		_slots[destination_index] = source
	else:
		return _failure("A partial move cannot replace a different item stack.")
	_mark_changed()
	return {"ok": true, "moved": amount}


func transfer_to(target: InventorySystem, source_slot: int, quantity: int = -1) -> Dictionary:
	_ensure_initialized()
	if target == null or target == self:
		return _failure("A different target inventory is required.")
	target._ensure_initialized()
	if not _is_valid_slot(source_slot) or _slots[source_slot].is_empty():
		return _failure("Source slot is empty or invalid.")
	var source: Dictionary = _slots[source_slot].duplicate(true)
	var available: int = int(source["quantity"])
	var requested: int = available if quantity == -1 else quantity
	if requested < 1 or requested > available:
		return _failure("Transfer quantity is outside the source stack.")
	var item_id: StringName = StringName(str(source["item_id"]))
	var plan: Dictionary = target._plan_add(item_id, requested, source["metadata"])
	if not bool(plan.get("ok", false)) or int(plan.get("added", 0)) == 0:
		return _failure(str(plan.get("error", "Target inventory has no capacity.")))
	var transferred: int = int(plan["added"])
	# Mutate both inventories before emitting either change signal, so observers never see duplication.
	target._apply_slot_plan(plan["changes"])
	_decrement_slot(source_slot, transferred)
	target._mark_changed()
	_mark_changed()
	return {
		"ok": true,
		"complete": transferred == requested,
		"transferred": transferred,
		"remainder": requested - transferred,
	}


func equip_item(source_slot: int, equipment_slot: StringName) -> Dictionary:
	_ensure_initialized()
	if str(equipment_slot).is_empty():
		return _failure("Equipment slot ID must not be empty.")
	if not _is_valid_slot(source_slot) or _slots[source_slot].is_empty():
		return _failure("Equipment source slot is empty or invalid.")
	var source: Dictionary = _slots[source_slot].duplicate(true)
	var item_id: StringName = StringName(str(source["item_id"]))
	var definition: ItemDefinition = get_definition(item_id)
	if definition == null or definition.equipment_slot != equipment_slot:
		return _failure("Item cannot be equipped in the requested slot.")
	var projected_slots: Array[Dictionary] = _slots.duplicate(true)
	_decrement_slot_in(projected_slots, source_slot, 1)
	var previous: Dictionary = _equipment.get(equipment_slot, {}).duplicate(true)
	var return_plan: Dictionary = {"ok": true, "added": 0, "remainder": 0, "changes": []}
	if not previous.is_empty():
		return_plan = _plan_add(
			StringName(str(previous["item_id"])), 1, previous["metadata"], projected_slots
		)
		if not bool(return_plan.get("ok", false)) or int(return_plan.get("remainder", 1)) != 0:
			return _failure("Inventory has no room to return the currently equipped item.")
	_decrement_slot(source_slot, 1)
	if not previous.is_empty():
		_apply_slot_plan(return_plan["changes"])
	_equipment[equipment_slot] = _make_stack(item_id, 1, source["metadata"])
	_mark_changed()
	return {"ok": true, "equipped": item_id, "equipment_slot": equipment_slot}


func unequip_item(equipment_slot: StringName) -> Dictionary:
	_ensure_initialized()
	var equipped: Dictionary = _equipment.get(equipment_slot, {}).duplicate(true)
	if equipped.is_empty():
		return _failure("Equipment slot is empty.")
	var plan: Dictionary = _plan_add(
		StringName(str(equipped["item_id"])), int(equipped["quantity"]), equipped["metadata"]
	)
	if not bool(plan.get("ok", false)) or int(plan.get("remainder", 1)) != 0:
		return _failure("Inventory has no room to unequip this item.")
	_apply_slot_plan(plan["changes"])
	_equipment.erase(equipment_slot)
	_mark_changed()
	return {"ok": true, "unequipped": equipped["item_id"]}


func serialize_state() -> Dictionary:
	_ensure_initialized()
	var saved_slots: Array[Dictionary] = []
	for stack in _slots:
		saved_slots.append({} if stack.is_empty() else _serialize_stack(stack))
	var saved_equipment: Dictionary = {}
	for equipment_slot in _equipment:
		saved_equipment[str(equipment_slot)] = _serialize_stack(_equipment[equipment_slot])
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"owner_id": str(owner_id),
		"slot_capacity": _slots.size(),
		"slots": saved_slots,
		"equipment": saved_equipment,
		"revision": _revision,
	}


func can_restore_state(state: Variant, require_owner_match: bool = true) -> bool:
	_ensure_initialized()
	return bool(_build_restore_plan(state, require_owner_match).get("ok", false))


func restore_state(state: Dictionary, require_owner_match: bool = true) -> Dictionary:
	_ensure_initialized()
	var plan: Dictionary = _build_restore_plan(state, require_owner_match)
	if not bool(plan.get("ok", false)):
		return _failure(str(plan.get("error", "Saved inventory is invalid.")))
	_slots = plan["slots"]
	_equipment = plan["equipment"]
	_revision = int(plan["revision"]) + 1
	inventory_changed.emit(owner_id, _revision)
	return {
		"ok": true,
		"owner_id": owner_id,
		"slot_capacity": int(plan["capacity"]),
		"revision": _revision,
	}


func reset_to_defaults() -> void:
	_ensure_initialized()
	_slots.clear()
	for _index in range(_default_slot_capacity):
		_slots.append({})
	_equipment.clear()
	_revision += 1
	inventory_changed.emit(owner_id, _revision)


func _build_restore_plan(state: Variant, require_owner_match: bool) -> Dictionary:
	if not state is Dictionary:
		return {"ok": false, "error": "Inventory data is not an object."}
	var raw_schema_version: Variant = state.get("schema_version", null)
	if not _is_integer_number(raw_schema_version) or int(raw_schema_version) != SAVE_SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported inventory schema version."}
	var raw_owner: Variant = state.get("owner_id", null)
	if typeof(raw_owner) != TYPE_STRING or str(raw_owner).strip_edges().is_empty():
		return {"ok": false, "error": "Inventory owner ID is missing or invalid."}
	var saved_owner: StringName = StringName(raw_owner)
	if require_owner_match and saved_owner != owner_id:
		return {"ok": false, "error": "Saved inventory belongs to a different owner."}
	var raw_slots: Variant = state.get("slots", null)
	var raw_capacity: Variant = state.get("slot_capacity", null)
	if not _is_integer_number(raw_capacity):
		return {"ok": false, "error": "Saved inventory capacity is invalid."}
	var capacity: int = int(raw_capacity)
	if (
		not raw_slots is Array
		or capacity < 1
		or capacity > MAX_SLOT_COUNT
		or raw_slots.size() != capacity
	):
		return {"ok": false, "error": "Saved inventory slot array is invalid."}
	var raw_revision: Variant = state.get("revision", 0)
	if not _is_integer_number(raw_revision) or int(raw_revision) < 0:
		return {"ok": false, "error": "Saved inventory revision is invalid."}
	var candidate_slots: Array[Dictionary] = []
	for raw_stack in raw_slots:
		if raw_stack is Dictionary and raw_stack.is_empty():
			candidate_slots.append({})
			continue
		var stack_result: Dictionary = _restore_stack(raw_stack)
		if not bool(stack_result.get("ok", false)):
			return {
				"ok": false,
				"error": str(stack_result.get("error", "Saved inventory stack is invalid.")),
			}
		candidate_slots.append(stack_result["stack"])
	var raw_equipment: Variant = state.get("equipment", {})
	if not raw_equipment is Dictionary:
		return {"ok": false, "error": "Saved equipment map is invalid."}
	var candidate_equipment: Dictionary = {}
	for raw_equipment_slot in raw_equipment:
		if typeof(raw_equipment_slot) != TYPE_STRING:
			return {"ok": false, "error": "Equipment slot IDs must be strings."}
		var equipment_slot: StringName = StringName(raw_equipment_slot)
		if str(equipment_slot).is_empty():
			return {"ok": false, "error": "Equipment slot ID is empty."}
		var stack_result: Dictionary = _restore_stack(
			raw_equipment[raw_equipment_slot], equipment_slot
		)
		if not bool(stack_result.get("ok", false)):
			return {
				"ok": false,
				"error": str(stack_result.get("error", "Saved equipment stack is invalid.")),
			}
		candidate_equipment[equipment_slot] = stack_result["stack"]
	return {
		"ok": true,
		"capacity": capacity,
		"revision": int(raw_revision),
		"slots": candidate_slots,
		"equipment": candidate_equipment,
	}


func _build_transaction_plan(removals: Array, additions: Array) -> Dictionary:
	if removals.is_empty() and additions.is_empty():
		return {"ok": false, "error": "A transaction must change inventory contents."}
	var candidate_slots: Array[Dictionary] = _slots.duplicate(true)
	var removed_total: int = 0
	for raw_operation in removals:
		if not raw_operation is Dictionary:
			return {"ok": false, "error": "Removal entries must be objects."}
		var operation: Dictionary = raw_operation
		var parsed: Dictionary = _parse_transaction_operation(operation)
		if not bool(parsed.get("ok", false)):
			return parsed
		var item_id: StringName = parsed["item_id"]
		var quantity: int = parsed["quantity"]
		var metadata: Dictionary = parsed["metadata"]
		if get_definition(item_id) == null:
			return {"ok": false, "error": "Removal item definition is not registered."}
		var available: int = 0
		for stack in candidate_slots:
			if _stack_matches(stack, item_id, metadata):
				available += int(stack["quantity"])
		if available < quantity:
			return {"ok": false, "error": "Not enough ingredients; inventory was not changed."}
		var remaining: int = quantity
		for index in range(candidate_slots.size()):
			if not _stack_matches(candidate_slots[index], item_id, metadata):
				continue
			var removed: int = mini(remaining, int(candidate_slots[index]["quantity"]))
			_decrement_slot_in(candidate_slots, index, removed)
			remaining -= removed
			if remaining == 0:
				break
		removed_total += quantity
	var added_total: int = 0
	for raw_operation in additions:
		if not raw_operation is Dictionary:
			return {"ok": false, "error": "Addition entries must be objects."}
		var operation: Dictionary = raw_operation
		var parsed: Dictionary = _parse_transaction_operation(operation)
		if not bool(parsed.get("ok", false)):
			return parsed
		var item_id: StringName = parsed["item_id"]
		var quantity: int = parsed["quantity"]
		var metadata: Dictionary = parsed["metadata"]
		var add_plan: Dictionary = _plan_add(item_id, quantity, metadata, candidate_slots)
		if not bool(add_plan.get("ok", false)):
			return {"ok": false, "error": str(add_plan.get("error", "Output item is invalid."))}
		if int(add_plan.get("remainder", quantity)) > 0:
			return {
				"ok": false,
				"error": "Inventory has insufficient output capacity; nothing was changed."
			}
		_apply_slot_plan_to(candidate_slots, add_plan["changes"])
		added_total += quantity
	if removed_total == 0 and added_total == 0:
		return {"ok": false, "error": "A transaction must change inventory contents."}
	return {
		"ok": true,
		"slots": candidate_slots,
		"removed": removed_total,
		"added": added_total,
	}


func _parse_transaction_operation(operation: Dictionary) -> Dictionary:
	if (
		operation.size() < 2
		or operation.size() > 3
		or not operation.has("item_id")
		or not operation.has("quantity")
	):
		return {"ok": false, "error": "Inventory transaction entries need item_id and quantity."}
	var raw_item_id: Variant = operation.get("item_id")
	var raw_quantity: Variant = operation.get("quantity")
	var raw_metadata: Variant = operation.get("metadata", {})
	if (
		(typeof(raw_item_id) != TYPE_STRING and typeof(raw_item_id) != TYPE_STRING_NAME)
		or str(raw_item_id).strip_edges().is_empty()
		or not _is_integer_number(raw_quantity)
		or int(raw_quantity) < 1
		or int(raw_quantity) > 999999
		or not raw_metadata is Dictionary
		or not _is_json_value(raw_metadata, 0)
	):
		return {
			"ok": false, "error": "Inventory transaction item ID, quantity, or metadata is invalid."
		}
	for key in operation:
		if key not in ["item_id", "quantity", "metadata"]:
			return {"ok": false, "error": "Inventory transaction contains an unknown field."}
	return {
		"ok": true,
		"item_id": StringName(str(raw_item_id)),
		"quantity": int(raw_quantity),
		"metadata": raw_metadata.duplicate(true),
	}


func _plan_add(
	item_id: StringName, quantity: int, metadata: Dictionary, slots_override: Array[Dictionary] = []
) -> Dictionary:
	var definition: ItemDefinition = get_definition(item_id)
	if definition == null:
		return {"ok": false, "error": "Item definition is not registered."}
	if quantity < 1:
		return {"ok": false, "error": "Quantity must be positive."}
	var target_slots: Array[Dictionary] = _slots
	if slots_override.size() == _slots.size():
		target_slots = slots_override
	var changes: Array[Dictionary] = []
	var remaining: int = quantity
	for index in range(target_slots.size()):
		var stack: Dictionary = target_slots[index]
		if not _stack_matches(stack, item_id, metadata):
			continue
		var free_space: int = definition.max_stack_size - int(stack["quantity"])
		if free_space <= 0:
			continue
		var amount_to_add: int = mini(remaining, free_space)
		(
			changes
			. append(
				{
					"index": index,
					"stack": _make_stack(item_id, int(stack["quantity"]) + amount_to_add, metadata),
				}
			)
		)
		remaining -= amount_to_add
		if remaining == 0:
			break
	if remaining > 0:
		for index in range(target_slots.size()):
			if not target_slots[index].is_empty():
				continue
			var amount_to_add: int = mini(remaining, definition.max_stack_size)
			changes.append({"index": index, "stack": _make_stack(item_id, amount_to_add, metadata)})
			remaining -= amount_to_add
			if remaining == 0:
				break
	var added: int = quantity - remaining
	return {
		"ok": true,
		"added": added,
		"remainder": remaining,
		"changes": changes,
	}


func _apply_slot_plan(changes: Array[Dictionary]) -> void:
	_apply_slot_plan_to(_slots, changes)


func _apply_slot_plan_to(slots: Array[Dictionary], changes: Array[Dictionary]) -> void:
	for change in changes:
		var index: int = int(change["index"])
		slots[index] = change["stack"].duplicate(true)


func _decrement_slot(slot_index: int, quantity: int) -> void:
	_decrement_slot_in(_slots, slot_index, quantity)


func _decrement_slot_in(slots: Array[Dictionary], slot_index: int, quantity: int) -> void:
	var stack: Dictionary = slots[slot_index]
	var remaining: int = int(stack["quantity"]) - quantity
	slots[slot_index] = (
		{}
		if remaining <= 0
		else _make_stack(StringName(str(stack["item_id"])), remaining, stack["metadata"])
	)


func _restore_stack(value: Variant, required_equipment_slot: StringName = &"") -> Dictionary:
	if not value is Dictionary:
		return {"ok": false, "error": "Stack data is not an object."}
	var raw_item_id: Variant = value.get("item_id", null)
	var raw_quantity: Variant = value.get("quantity", null)
	var metadata: Variant = value.get("metadata", null)
	if typeof(raw_item_id) != TYPE_STRING or str(raw_item_id).strip_edges().is_empty():
		return {"ok": false, "error": "Stack item ID is missing or invalid."}
	if not _is_integer_number(raw_quantity):
		return {"ok": false, "error": "Stack quantity must be an integer."}
	var item_id: StringName = StringName(raw_item_id)
	var definition: ItemDefinition = get_definition(item_id)
	var quantity: int = int(raw_quantity)
	if definition == null or quantity < 1 or quantity > definition.max_stack_size:
		return {"ok": false, "error": "Stack references an unknown item or invalid quantity."}
	if not metadata is Dictionary or not _is_json_value(metadata, 0):
		return {"ok": false, "error": "Stack metadata is invalid."}
	if not str(required_equipment_slot).is_empty():
		if definition.equipment_slot != required_equipment_slot or quantity != 1:
			return {"ok": false, "error": "Equipped item does not match its equipment slot."}
	return {"ok": true, "stack": _make_stack(item_id, quantity, metadata)}


func _serialize_stack(stack: Dictionary) -> Dictionary:
	return {
		"item_id": str(stack["item_id"]),
		"quantity": int(stack["quantity"]),
		"metadata": stack["metadata"].duplicate(true),
	}


func _make_stack(item_id: StringName, quantity: int, metadata: Dictionary) -> Dictionary:
	return {
		"item_id": item_id,
		"quantity": quantity,
		"metadata": metadata.duplicate(true),
	}


func _stack_matches(stack: Dictionary, item_id: StringName, metadata: Dictionary) -> bool:
	return (
		not stack.is_empty()
		and StringName(str(stack.get("item_id", ""))) == item_id
		and stack.get("metadata", {}) == metadata
	)


func _is_valid_slot(index: int) -> bool:
	return index >= 0 and index < _slots.size()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_default_slot_capacity = clampi(starting_slots, 1, MAX_SLOT_COUNT)
	var capacity: int = _default_slot_capacity
	_slots.clear()
	for _index in range(capacity):
		_slots.append({})
	_initialized = true


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number


func _is_json_value(value: Variant, depth: int) -> bool:
	if depth > MAX_METADATA_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for item in value:
				if not _is_json_value(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) != TYPE_STRING or not _is_json_value(value[key], depth + 1):
					return false
			return true
		_:
			return false


func _mark_changed() -> void:
	_revision += 1
	inventory_changed.emit(owner_id, _revision)


func _failure(message: String) -> Dictionary:
	operation_rejected.emit(owner_id, message)
	return {"ok": false, "error": message}
