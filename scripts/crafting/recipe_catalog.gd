class_name RecipeCatalog
extends RefCounted

var _definitions: Dictionary = {}


func load_default_recipes() -> bool:
	return load_recipe_paths(
		PackedStringArray(
			[
				"res://data/recipes/fiber_cord.tres",
				"res://data/recipes/timber_plank.tres",
				"res://data/recipes/forager_meal.tres",
				"res://data/recipes/conductive_coil.tres",
			]
		)
	)


func load_recipe_paths(paths: PackedStringArray) -> bool:
	var resources: Array[Resource] = []
	for path in paths:
		var definition: RecipeDefinition = load(path) as RecipeDefinition
		if definition == null:
			return false
		resources.append(definition)
	return load_recipes(resources)


func load_recipes(recipes: Array) -> bool:
	var candidate: Dictionary = {}
	for raw_recipe in recipes:
		if not raw_recipe is RecipeDefinition:
			return false
		var recipe: RecipeDefinition = raw_recipe as RecipeDefinition
		if not recipe.is_valid() or candidate.has(recipe.recipe_id):
			return false
		candidate[recipe.recipe_id] = recipe
	if candidate.is_empty():
		return false
	_definitions = candidate
	return true


func register_recipe(recipe: RecipeDefinition) -> bool:
	if recipe == null or not recipe.is_valid() or _definitions.has(recipe.recipe_id):
		return false
	_definitions[recipe.recipe_id] = recipe
	return true


func get_recipe(recipe_id: StringName) -> RecipeDefinition:
	return _definitions.get(recipe_id) as RecipeDefinition


func get_recipes() -> Array[RecipeDefinition]:
	var ids: Array[String] = []
	for recipe_id in _definitions.keys():
		ids.append(str(recipe_id))
	ids.sort()
	var result: Array[RecipeDefinition] = []
	for recipe_id in ids:
		result.append(_definitions[StringName(recipe_id)] as RecipeDefinition)
	return result
