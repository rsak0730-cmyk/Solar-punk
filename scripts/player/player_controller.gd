class_name PlayerController
extends CharacterBody3D

signal interaction_attempted(target: Object)
signal interaction_feedback(message: String)
signal build_mode_requested
signal craft_requested
signal farm_panel_requested

@export var walk_speed: float = 4.5
@export var sprint_multiplier: float = 1.55
@export var jump_velocity: float = 6.0
@export var ground_acceleration: float = 22.0
@export var ground_deceleration: float = 28.0
@export var air_acceleration: float = 8.0
@export var gravity: float = 19.6
@export_range(0.0, 0.35, 0.01) var jump_buffer_seconds: float = 0.14
@export_range(0.0, 0.3, 0.01) var coyote_time_seconds: float = 0.12

var _jump_buffer_remaining: float = 0.0
var _coyote_time_remaining: float = 0.0

@onready var camera_manager: CameraManager = $CameraManager
@onready var inventory: InventorySystem = $Inventory
@onready var _visual: PlayerCharacterVisual = $Visual


func _ready() -> void:
	add_to_group("player_character")
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.04
	if OS.get_name() != "Android" and OS.get_name() != "iOS":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	call_deferred("_connect_mobile_look_input")


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("camera_toggle"):
		camera_manager.toggle_mode()
	if Input.is_action_just_pressed("build_mode"):
		build_mode_requested.emit()
	if Input.is_action_just_pressed("interact"):
		_try_interact()
	_update_movement(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_manager.add_look_delta(event.relative)
	elif event.is_action_pressed("pause") and not (event is InputEventKey and event.echo):
		_toggle_mouse_capture()
		get_viewport().set_input_as_handled()


func _update_movement(delta: float) -> void:
	var was_grounded: bool = is_on_floor()
	if was_grounded:
		_coyote_time_remaining = coyote_time_seconds
	else:
		_coyote_time_remaining = maxf(0.0, _coyote_time_remaining - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_remaining = jump_buffer_seconds
	else:
		_jump_buffer_remaining = maxf(0.0, _jump_buffer_remaining - delta)

	var input_vector: Vector2 = Input.get_vector(
		"move_left", "move_right", "move_forward", "move_backward"
	)
	var move_direction: Vector3 = (
		camera_manager.get_planar_right() * input_vector.x
		+ camera_manager.get_planar_forward() * -input_vector.y
	)
	if move_direction.length_squared() > 1.0:
		move_direction = move_direction.normalized()
	var current_speed: float = (
		walk_speed * (sprint_multiplier if Input.is_action_pressed("sprint") else 1.0)
	)
	var target_horizontal := Vector2(move_direction.x, move_direction.z) * current_speed
	var horizontal_velocity := Vector2(velocity.x, velocity.z)
	if move_direction.length_squared() > 0.001:
		var acceleration: float = ground_acceleration if was_grounded else air_acceleration
		horizontal_velocity = horizontal_velocity.move_toward(
			target_horizontal, acceleration * delta
		)
	else:
		var deceleration: float = ground_deceleration if was_grounded else air_acceleration * 0.35
		horizontal_velocity = horizontal_velocity.move_toward(Vector2.ZERO, deceleration * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.y

	if _jump_buffer_remaining > 0.0 and _coyote_time_remaining > 0.0:
		velocity.y = jump_velocity
		_jump_buffer_remaining = 0.0
		_coyote_time_remaining = 0.0
	elif was_grounded:
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= gravity * delta

	if move_direction.length_squared() > 0.001:
		var facing_yaw: float = atan2(-move_direction.x, -move_direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, facing_yaw, 1.0 - exp(-12.0 * delta))
	move_and_slide()
	var grounded_after_move: bool = is_on_floor()
	if not was_grounded and grounded_after_move:
		_visual.notify_landed()
	var planar_speed: float = Vector2(velocity.x, velocity.z).length()
	_visual.update_locomotion(
		planar_speed, velocity.y, grounded_after_move, Input.is_action_pressed("sprint"), delta
	)


func _try_interact() -> void:
	var target: Interactable = camera_manager.get_interaction_target()
	var outcome: Dictionary = camera_manager.try_interact(self)
	interaction_attempted.emit(target)
	var feedback: String = str(outcome.get("feedback", ""))
	if not feedback.is_empty():
		interaction_feedback.emit(feedback)
	if bool(outcome.get("ok", false)):
		_visual.notify_interaction()


func _connect_mobile_look_input() -> void:
	var mobile_controls: Node = get_tree().get_first_node_in_group("mobile_controls")
	if mobile_controls == null or not mobile_controls.has_signal("look_dragged"):
		return
	var look_callable := Callable(camera_manager, "add_look_delta")
	if not mobile_controls.is_connected("look_dragged", look_callable):
		mobile_controls.connect("look_dragged", look_callable)
	var action_callable := Callable(self, "_on_mobile_action_activated")
	if (
		mobile_controls.has_signal("action_activated")
		and not mobile_controls.is_connected("action_activated", action_callable)
	):
		mobile_controls.connect("action_activated", action_callable)


func _on_mobile_action_activated(action_name: String) -> void:
	match action_name:
		"interact":
			_try_interact()
		"camera_toggle":
			camera_manager.toggle_mode()
		"build_mode":
			build_mode_requested.emit()
		"craft":
			craft_requested.emit()
		"farm_panel":
			farm_panel_requested.emit()


func _toggle_mouse_capture() -> void:
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		return
	Input.mouse_mode = (
		Input.MOUSE_MODE_VISIBLE
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		else Input.MOUSE_MODE_CAPTURED
	)
