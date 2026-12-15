class_name InteractionDetector
extends RayCast3D

signal target_changed(target: Interactable, prompt: String)

@export_range(0.5, 12.0, 0.1) var max_interaction_distance: float = 3.6
@export_flags_3d_physics var target_collision_mask: int = 1

var actor: Node
var current_target: Interactable
var current_prompt: String = ""


func _ready() -> void:
	enabled = true
	collide_with_areas = true
	collision_mask = target_collision_mask
	target_position = Vector3(0.0, 0.0, -max_interaction_distance)


func _process(_delta: float) -> void:
	refresh_target()


func set_actor(value: Node) -> void:
	actor = value
	refresh_target()


func refresh_target() -> void:
	if not is_inside_tree() or actor == null or not is_instance_valid(actor):
		_set_target(null, "")
		return
	target_position = Vector3(0.0, 0.0, -max_interaction_distance)
	force_raycast_update()
	var next_target: Interactable
	var next_prompt: String = ""
	if is_colliding():
		var collider: Object = get_collider()
		if collider is Node:
			var candidate: Node = collider as Node
			while candidate != null:
				if candidate is Interactable:
					var interactable := candidate as Interactable
					if interactable.is_interaction_available(actor):
						var prompt: String = (
							interactable.get_interaction_prompt(actor).strip_edges()
						)
						if not prompt.is_empty():
							next_target = interactable
							next_prompt = prompt
						break
				candidate = candidate.get_parent()
	_set_target(next_target, next_prompt)


func try_interact(actor_override: Node = null) -> Dictionary:
	var acting_node: Node = actor_override if actor_override != null else actor
	refresh_target()
	if not is_instance_valid(current_target):
		return {"ok": false, "error": "No available interaction is in view."}
	return current_target.execute_interaction(acting_node)


func _set_target(next_target: Interactable, next_prompt: String) -> void:
	if current_target == next_target and current_prompt == next_prompt:
		return
	current_target = next_target
	current_prompt = next_prompt
	target_changed.emit(current_target, current_prompt)
