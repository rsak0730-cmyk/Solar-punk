class_name SoilDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var soil_id: StringName = &""
@export var display_name: String = ""
@export_range(0.25, 3.0, 0.05) var water_retention_multiplier: float = 1.0
@export_range(0.25, 3.0, 0.05) var fertility_multiplier: float = 1.0


func is_valid() -> bool:
	return (
		_is_domain_id(soil_id, "solarworld.soil.")
		and not display_name.strip_edges().is_empty()
		and is_finite(water_retention_multiplier)
		and water_retention_multiplier >= 0.25
		and water_retention_multiplier <= 3.0
		and is_finite(fertility_multiplier)
		and fertility_multiplier >= 0.25
		and fertility_multiplier <= 3.0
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
