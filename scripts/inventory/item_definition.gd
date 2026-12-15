class_name ItemDefinition
extends Resource

@export var item_id: StringName = &""
@export var display_name: String = ""
@export var category: StringName = &"resource"
@export_range(1, 9999, 1) var max_stack_size: int = 99
@export var equipment_slot: StringName = &""
@export var tags: PackedStringArray = PackedStringArray()


func is_valid() -> bool:
	return (
		not str(item_id).strip_edges().is_empty()
		and not display_name.strip_edges().is_empty()
		and not str(category).strip_edges().is_empty()
		and max_stack_size >= 1
		and max_stack_size <= 9999
	)
