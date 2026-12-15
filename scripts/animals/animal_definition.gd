class_name AnimalDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var species_id: StringName = &""
@export var display_name: String = ""
@export var visual_kind: StringName = &""
@export var feed_item_id: StringName = &""
@export var foraged_item_id: StringName = &""
@export_range(1, 99, 1) var foraged_quantity: int = 1
@export_range(10.0, 7200.0, 1.0) var forage_interval_seconds: float = 45.0
@export_range(1.0, 100.0, 1.0) var hunger_loss_per_minute: float = 2.0
@export_range(1.0, 100.0, 1.0) var feed_satiation: float = 36.0
@export_range(1.0, 100.0, 1.0) var trust_per_feed: float = 28.0
@export_range(1.0, 100.0, 1.0) var condition_recovery_per_feed: float = 12.0
@export_range(0.0, 100.0, 1.0) var minimum_condition_for_forage: float = 55.0
@export_range(0.0, 100.0, 1.0) var minimum_trust_for_forage: float = 20.0
@export_range(0.0, 100.0, 1.0) var minimum_hunger_for_forage: float = 20.0
@export_range(0.0, 20.0, 0.5) var wander_radius: float = 6.0
@export_range(0.1, 4.0, 0.1) var wander_speed: float = 0.65
@export_range(8.0, 96.0, 1.0) var active_simulation_range: float = 36.0
@export_range(1, 16, 1) var maximum_instances_per_island: int = 8


func is_valid() -> bool:
	return (
		_is_domain_id(species_id, "solarworld.animal.")
		and not display_name.strip_edges().is_empty()
		and visual_kind == &"mossback_forager"
		and _is_domain_id(feed_item_id, "solarworld.food.")
		and _is_domain_id(foraged_item_id, "solarworld.animal_product.")
		and foraged_quantity >= 1
		and foraged_quantity <= 99
		and is_finite(forage_interval_seconds)
		and forage_interval_seconds >= 10.0
		and forage_interval_seconds <= 7200.0
		and is_finite(hunger_loss_per_minute)
		and hunger_loss_per_minute > 0.0
		and is_finite(feed_satiation)
		and feed_satiation > 0.0
		and feed_satiation <= 100.0
		and is_finite(trust_per_feed)
		and trust_per_feed > 0.0
		and trust_per_feed <= 100.0
		and is_finite(condition_recovery_per_feed)
		and condition_recovery_per_feed > 0.0
		and condition_recovery_per_feed <= 100.0
		and _valid_percentage(minimum_condition_for_forage)
		and _valid_percentage(minimum_trust_for_forage)
		and _valid_percentage(minimum_hunger_for_forage)
		and is_finite(wander_radius)
		and wander_radius >= 0.0
		and wander_radius <= 20.0
		and is_finite(wander_speed)
		and wander_speed >= 0.1
		and wander_speed <= 4.0
		and is_finite(active_simulation_range)
		and active_simulation_range >= 8.0
		and active_simulation_range <= 96.0
		and maximum_instances_per_island >= 1
		and maximum_instances_per_island <= 16
	)


func _valid_percentage(value: float) -> bool:
	return is_finite(value) and value >= 0.0 and value <= 100.0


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
