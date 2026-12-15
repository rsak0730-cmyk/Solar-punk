class_name ResourceNodeDefinition
extends Resource

@export var resource_id: StringName = &""
@export var display_name: String = ""
@export var item_id: StringName = &""
@export_range(1, 99, 1) var quantity_per_harvest: int = 1
@export_range(1, 99, 1) var harvest_uses: int = 1
@export_enum("Fern:fern", "Tree:tree", "Stone:stone") var visual_style: String = "fern"


func is_valid() -> bool:
	return (
		not str(resource_id).strip_edges().is_empty()
		and not display_name.strip_edges().is_empty()
		and not str(item_id).strip_edges().is_empty()
		and quantity_per_harvest >= 1
		and quantity_per_harvest <= 99
		and harvest_uses >= 1
		and harvest_uses <= 99
		and visual_style in ["fern", "tree", "stone"]
	)
