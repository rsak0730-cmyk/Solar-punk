class_name CraftingSystem
extends Node

signal craft_state_changed(state: Dictionary)
signal craft_completed(recipe_id: StringName, outcome: Dictionary)

var catalog: RecipeCatalog = RecipeCatalog.new()
var _pending_recipe_id: StringName = &""
var _pending_inventory: InventorySystem
var _pending_station_id: StringName = &"hand"
var _station_power_check: Callable = Callable()


func _ready() -> void:
	if not catalog.load_default_recipes():
		push_error("CraftingSystem could not load its validated recipe catalogue.")


func set_station_power_check(check: Callable) -> void:
	_station_power_check = check


func get_available_recipes(station_id: StringName = &"hand") -> Array[RecipeDefinition]:
	var result: Array[RecipeDefinition] = []
	for recipe in catalog.get_recipes():
		if recipe.workstation_id == &"hand" or recipe.workstation_id == station_id:
			result.append(recipe)
	return result


func begin_craft(
	recipe_id: StringName, inventory: InventorySystem, station_id: StringName = &"hand"
) -> Dictionary:
	if _pending_recipe_id != &"":
		return _failure("Finish or cancel the selected recipe first.")
	var recipe: RecipeDefinition = catalog.get_recipe(recipe_id)
	if recipe == null:
		return _failure("Recipe ID is unknown or duplicated.")
	if inventory == null or not is_instance_valid(inventory):
		return _failure("A valid player inventory is required.")
	if not _station_matches(recipe, station_id):
		return _failure("This recipe requires its matching nearby workstation.")
	if recipe.requires_power and not _station_has_power(recipe, station_id):
		return _failure("The Smart Workbench needs sufficient renewable power to run this recipe.")
	var plan: Dictionary = inventory.transact(
		recipe.ingredients,
		[{"item_id": recipe.output_item_id, "quantity": recipe.output_quantity}],
		true
	)
	if not bool(plan.get("ok", false)):
		return _failure(str(plan.get("error", "Recipe requirements are not met.")))
	# Selection is a cancellable confirmation, not a reservation; no items move until confirm.
	_pending_recipe_id = recipe.recipe_id
	_pending_inventory = inventory
	_pending_station_id = station_id
	var state: Dictionary = {
		"ok": true,
		"pending_recipe_id": _pending_recipe_id,
		"station_id": _pending_station_id,
	}
	craft_state_changed.emit(state)
	return state


func confirm_pending_craft(station_id: StringName = &"hand") -> Dictionary:
	if _pending_recipe_id == &"" or not is_instance_valid(_pending_inventory):
		return _failure("There is no selected recipe to confirm.")
	var recipe: RecipeDefinition = catalog.get_recipe(_pending_recipe_id)
	if recipe == null or not _station_matches(recipe, station_id):
		return _failure("The required workstation is no longer available.")
	if recipe.requires_power and not _station_has_power(recipe, station_id):
		return _failure("Power was lost; the machine did not consume ingredients.")
	var outcome: Dictionary = _pending_inventory.transact(
		recipe.ingredients, [{"item_id": recipe.output_item_id, "quantity": recipe.output_quantity}]
	)
	if not bool(outcome.get("ok", false)):
		return outcome
	var completed_id: StringName = _pending_recipe_id
	_clear_pending()
	craft_completed.emit(completed_id, outcome)
	craft_state_changed.emit({"ok": true, "pending_recipe_id": &""})
	return {
		"ok": true,
		"recipe_id": completed_id,
		"item_id": recipe.output_item_id,
		"quantity": recipe.output_quantity,
	}


func cancel_pending_craft() -> Dictionary:
	if _pending_recipe_id == &"":
		return {"ok": true, "cancelled": false}
	var cancelled_id: StringName = _pending_recipe_id
	_clear_pending()
	craft_state_changed.emit({"ok": true, "pending_recipe_id": &""})
	return {"ok": true, "cancelled": true, "recipe_id": cancelled_id}


func get_pending_recipe() -> RecipeDefinition:
	return catalog.get_recipe(_pending_recipe_id)


func _station_matches(recipe: RecipeDefinition, station_id: StringName) -> bool:
	return recipe.workstation_id == &"hand" or recipe.workstation_id == station_id


func _station_has_power(recipe: RecipeDefinition, station_id: StringName) -> bool:
	return (
		not recipe.requires_power
		or (_station_power_check.is_valid() and bool(_station_power_check.call(station_id)))
	)


func _clear_pending() -> void:
	_pending_recipe_id = &""
	_pending_inventory = null
	_pending_station_id = &"hand"


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
