class_name FishingLocationDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var location_id: StringName = &""
@export var display_name: String = ""
@export var local_position: Vector2 = Vector2.ZERO
@export_range(1, 24, 1) var stock_capacity: int = 6
@export_range(1, 24, 1) var initial_stock: int = 6
@export_range(1.0, 3600.0, 1.0) var seconds_per_regenerated_catch: float = 45.0
@export_range(1.0, 8.0, 0.1) var interaction_range_m: float = 4.5
@export var loot_table: Array[Dictionary] = []


func is_valid() -> bool:
	if (
		not _is_domain_id(location_id, "solarworld.fishing_location.")
		or display_name.strip_edges().is_empty()
		or not is_finite(local_position.x)
		or not is_finite(local_position.y)
		or stock_capacity < 1
		or stock_capacity > 24
		or initial_stock < 0
		or initial_stock > stock_capacity
		or not is_finite(seconds_per_regenerated_catch)
		or seconds_per_regenerated_catch < 1.0
		or seconds_per_regenerated_catch > 3600.0
		or not is_finite(interaction_range_m)
		or interaction_range_m < 1.0
		or interaction_range_m > 8.0
		or loot_table.is_empty()
		or loot_table.size() > 16
	):
		return false
	var seen: Dictionary = {}
	for row in loot_table:
		if (
			row.size() != 3
			or not row.has("item_id")
			or not row.has("quantity")
			or not row.has("weight")
		):
			return false
		var raw_item_id: Variant = row.get("item_id")
		var raw_quantity: Variant = row.get("quantity")
		var raw_weight: Variant = row.get("weight")
		if (
			(not _is_text_id(raw_item_id))
			or not _is_loot_item_id(StringName(str(raw_item_id)))
			or not _is_integer(raw_quantity)
			or int(raw_quantity) < 1
			or int(raw_quantity) > 99
			or not _is_integer(raw_weight)
			or int(raw_weight) < 1
			or int(raw_weight) > 10000
		):
			return false
		var item_id: StringName = StringName(str(raw_item_id))
		if seen.has(item_id):
			return false
		seen[item_id] = true
	return true


func get_item_ids() -> Array[StringName]:
	var ids: Array[String] = []
	for row in loot_table:
		ids.append(str(row["item_id"]))
	ids.sort()
	var result: Array[StringName] = []
	for item_id in ids:
		result.append(StringName(item_id))
	return result


func select_loot(catch_ordinal: int, island_seed: int) -> Dictionary:
	if not is_valid() or catch_ordinal < 1:
		return {}
	var total_weight: int = 0
	for row in loot_table:
		total_weight += int(row["weight"])
	var deterministic_seed: int = (
		(abs(island_seed) ^ int(location_id.hash()) ^ catch_ordinal * 104729) % 9007199254740000
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = deterministic_seed
	var roll: int = rng.randi_range(1, total_weight)
	for row in loot_table:
		roll -= int(row["weight"])
		if roll <= 0:
			return {
				"item_id": StringName(str(row["item_id"])),
				"quantity": int(row["quantity"]),
			}
	return {}


func _is_loot_item_id(value: StringName) -> bool:
	return (
		_is_domain_id(value, "solarworld.aquatic_item.")
		or _is_domain_id(value, "solarworld.material.")
	)


func _is_domain_id(value: StringName, prefix: String) -> bool:
	var text: String = str(value)
	if not text.begins_with(prefix) or text.length() > 100:
		return false
	var suffix: String = text.trim_prefix(prefix)
	if suffix.is_empty():
		return false
	for character in suffix:
		if not VALID_ID_CHARACTERS.contains(character):
			return false
	return true


func _is_text_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME


func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
