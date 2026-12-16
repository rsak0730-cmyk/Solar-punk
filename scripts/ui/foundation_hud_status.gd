class_name FoundationHudStatus
extends RefCounted


static func refresh_inventory(player: PlayerController, inventory_label: Label) -> void:
	if not is_instance_valid(inventory_label) or not is_instance_valid(player):
		return
	var inventory: InventorySystem = player.inventory
	var occupied_slots: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			occupied_slots += 1
	var fiber_count: int = inventory.get_item_count(&"solarworld.material.plant_fiber")
	var wood_count: int = inventory.get_item_count(&"solarworld.material.wood")
	var stone_count: int = inventory.get_item_count(&"solarworld.material.stone")
	var cord_count: int = inventory.get_item_count(&"solarworld.material.fiber_cord")
	var plank_count: int = inventory.get_item_count(&"solarworld.material.timber_plank")
	var sunbean_count: int = inventory.get_item_count(&"solarworld.seed.sunbean")
	var cloudroot_count: int = inventory.get_item_count(&"solarworld.seed.cloudroot")
	var water_count: int = inventory.get_item_count(&"solarworld.liquid.rainwater_flask")
	var meal_count: int = inventory.get_item_count(&"solarworld.food.forager_meal")
	var backpack_summary: String = (
		"Pack %d/%d · Fiber %d · Wood %d · Stone %d · Cord %d · Plank %d"
		% [
			occupied_slots,
			inventory.get_slot_count(),
			fiber_count,
			wood_count,
			stone_count,
			cord_count,
			plank_count,
		]
	)
	var farm_summary: String = (
		"Seeds %d/%d · Water %d · Meals %d"
		% [sunbean_count, cloudroot_count, water_count, meal_count]
	)
	inventory_label.text = backpack_summary + "\n" + farm_summary


static func update_status(
	status_label: Label,
	performance_label: Label,
	quality_manager: Node,
	notice_text: String,
	notice_expires_msec: int
) -> void:
	if not is_instance_valid(status_label) or not is_instance_valid(performance_label):
		return
	if Time.get_ticks_msec() < notice_expires_msec:
		status_label.text = notice_text
	else:
		var quality: Dictionary = {}
		if is_instance_valid(quality_manager):
			var raw_quality: Variant = quality_manager.call("get_status")
			if raw_quality is Dictionary:
				quality = raw_quality
		else:
			quality = {"requested_mode": "adaptive", "active_profile": "medium"}
		var mode_name: String = str(quality.get("requested_mode", "adaptive")).capitalize()
		var profile_name: String = str(quality.get("active_profile", "medium")).capitalize()
		var frame_ms: float = float(quality.get("p90_frame_ms", 0.0))
		var benchmark_text: String = (
			" · calibrating" if bool(quality.get("is_assessing", false)) else ""
		)
		var frame_text: String = " · p90 %.1f ms" % frame_ms if frame_ms > 0.0 else ""
		status_label.text = (
			"Graphics: %s / %s%s%s" % [mode_name, profile_name, frame_text, benchmark_text]
		)
	var fps: int = Engine.get_frames_per_second()
	var performance_text: String = (
		"FPS %d  ·  WASD / joystick move  ·  Shift sprint  ·  Space jump  ·  "
		+ "E use  ·  B build  ·  F farm  ·  drag / mouse look  ·  C camera  ·  F5 save"
	)
	performance_label.text = performance_text % fps
