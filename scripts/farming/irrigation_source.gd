class_name IrrigationSource
extends Interactable

@export var source_id: StringName = &""
@export var water_item_id: StringName = &"solarworld.liquid.rainwater_flask"


func get_available_water_units() -> int:
	return 0


func draw_water(_inventory: InventorySystem, _requested_units: int = 1) -> Dictionary:
	return {"ok": false, "error": "This irrigation source is not configured."}
