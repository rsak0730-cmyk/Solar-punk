class_name RecipeDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var recipe_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var workstation_id: StringName = &"hand"
@export var requires_power: bool = false
@export var ingredients: Array[Dictionary] = []
@export var output_item_id: StringName = &""
@export_range(1, 999, 1) var output_quantity: int = 1


func is_valid() -> bool:
	return (
		_is_domain_id(recipe_id, "solarworld.recipe.")
		and not display_name.strip_edges().is_empty()
		and (workstation_id == &"hand" or _is_domain_id(workstation_id, "solarworld.station."))
		and (not requires_power or workstation_id != &"hand")
		and _ingredients_are_valid()
		and _is_supported_recipe_item(output_item_id)
		and output_quantity >= 1
		and output_quantity <= 999
	)


func _ingredients_are_valid() -> bool:
	if ingredients.is_empty() or ingredients.size() > 8:
		return false
	var seen: Dictionary = {}
	for ingredient in ingredients:
		if (
			ingredient.size() != 2
			or not ingredient.has("item_id")
			or not ingredient.has("quantity")
		):
			return false
		var raw_item_id: Variant = ingredient.get("item_id")
		var raw_quantity: Variant = ingredient.get("quantity")
		if (
			not _is_text_id(raw_item_id)
			or not _is_supported_recipe_item(StringName(str(raw_item_id)))
			or not _is_integer(raw_quantity)
			or int(raw_quantity) < 1
			or int(raw_quantity) > 999
		):
			return false
		var item_id: StringName = StringName(str(raw_item_id))
		if seen.has(item_id):
			return false
		seen[item_id] = true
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


func _is_text_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME


func _is_supported_recipe_item(value: StringName) -> bool:
	for prefix in [
		"solarworld.material.",
		"solarworld.crop_item.",
		"solarworld.food.",
		"solarworld.animal_product.",
	]:
		if _is_domain_id(value, prefix):
			return true
	return false


func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
