class_name CropDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var crop_id: StringName = &""
@export var display_name: String = ""
@export var seed_item_id: StringName = &""
@export var harvest_item_id: StringName = &""
@export_range(1, 99, 1) var harvest_quantity: int = 1
@export_range(10.0, 7200.0, 1.0) var growth_seconds: float = 90.0
@export var soil_ids: PackedStringArray = PackedStringArray()
@export var environment_ids: PackedStringArray = PackedStringArray()
@export_range(0.0, 1.0, 0.01) var minimum_sunlight: float = 0.0
@export_range(0.0, 1.0, 0.01) var maximum_sunlight: float = 1.0
@export var minimum_temperature_c: float = 0.0
@export var maximum_temperature_c: float = 40.0
@export_range(0.0, 1.0, 0.01) var minimum_moisture: float = 0.08
@export_range(0.0, 100.0, 1.0) var minimum_health_for_growth: float = 20.0


func is_valid() -> bool:
	return (
		_is_domain_id(crop_id, "solarworld.crop.")
		and not display_name.strip_edges().is_empty()
		and _is_domain_id(seed_item_id, "solarworld.seed.")
		and _is_domain_id(harvest_item_id, "solarworld.crop_item.")
		and harvest_quantity >= 1
		and harvest_quantity <= 99
		and is_finite(growth_seconds)
		and growth_seconds >= 10.0
		and growth_seconds <= 7200.0
		and _string_ids_are_valid(soil_ids, "solarworld.soil.")
		and _string_ids_are_valid(environment_ids, "solarworld.environment.")
		and minimum_sunlight <= maximum_sunlight
		and is_finite(minimum_temperature_c)
		and is_finite(maximum_temperature_c)
		and minimum_temperature_c < maximum_temperature_c
		and minimum_moisture > 0.0
		and minimum_moisture <= 1.0
		and minimum_health_for_growth >= 0.0
		and minimum_health_for_growth <= 100.0
	)


func _string_ids_are_valid(values: PackedStringArray, prefix: String) -> bool:
	if values.is_empty() or values.size() > 8:
		return false
	var seen: Dictionary = {}
	for value in values:
		if not _is_domain_id(StringName(value), prefix) or seen.has(value):
			return false
		seen[value] = true
	return true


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
