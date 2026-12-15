class_name IrrigationToolContract
extends RefCounted

const WATERING_TOOL_ID: StringName = &"solarworld.tool.watering_can"
const WATER_ITEM_ID: StringName = &"solarworld.liquid.rainwater_flask"


static func can_water(inventory: InventorySystem) -> bool:
	return (
		inventory != null
		and is_instance_valid(inventory)
		and inventory.get_total_owned_count(WATERING_TOOL_ID) > 0
		and inventory.get_item_count(WATER_ITEM_ID) > 0
	)


static func consume_water(inventory: InventorySystem) -> Dictionary:
	if inventory == null or not is_instance_valid(inventory):
		return {"ok": false, "error": "A valid player inventory is required."}
	if inventory.get_total_owned_count(WATERING_TOOL_ID) <= 0:
		return {"ok": false, "error": "A watering can is required."}
	if inventory.get_item_count(WATER_ITEM_ID) <= 0:
		return {"ok": false, "error": "No rainwater flasks remain."}
	return inventory.transact([{"item_id": WATER_ITEM_ID, "quantity": 1}], [])
