class_name SolarVirtualJoystick
extends Control

signal vector_changed(value: Vector2)

@export_range(36.0, 110.0, 1.0) var base_radius: float = 74.0
@export_range(0.0, 0.5, 0.01) var deadzone: float = 0.12
@export var active_color: Color = Color(0.67, 0.92, 0.77, 0.84)

var value: Vector2 = Vector2.ZERO
var _pointer_id: int = -1
var _mouse_pressed: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(176.0, 176.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _pointer_id == -1:
			_pointer_id = event.index
			_update_from_position(event.position)
		elif not event.pressed and event.index == _pointer_id:
			_release_joystick()
	elif event is InputEventScreenDrag and event.index == _pointer_id:
		_update_from_position(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_pressed = event.pressed
		if _mouse_pressed:
			_update_from_position(event.position)
		else:
			_release_joystick()
	elif event is InputEventMouseMotion and _mouse_pressed:
		_update_from_position(event.position)


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(base_radius, minf(size.x, size.y) * 0.43)
	draw_circle(center, radius, Color(0.05, 0.14, 0.18, 0.35))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.82, 0.96, 0.87, 0.6), 2.0, true)
	var knob_position: Vector2 = center + value * radius * 0.63
	draw_circle(knob_position, radius * 0.35, active_color)
	draw_arc(knob_position, radius * 0.35, 0.0, TAU, 32, Color(0.93, 1.0, 0.92, 0.9), 2.0, true)


func _update_from_position(position: Vector2) -> void:
	var center: Vector2 = size * 0.5
	var offset: Vector2 = position - center
	var radius: float = maxf(1.0, minf(base_radius, minf(size.x, size.y) * 0.43))
	var magnitude: float = minf(offset.length(), radius) / radius
	if magnitude <= deadzone:
		_set_value(Vector2.ZERO)
		return
	var remapped_magnitude: float = (magnitude - deadzone) / (1.0 - deadzone)
	_set_value(offset.normalized() * remapped_magnitude)


func _set_value(new_value: Vector2) -> void:
	if value.is_equal_approx(new_value):
		return
	value = new_value
	_update_input_actions()
	vector_changed.emit(value)
	queue_redraw()


func _update_input_actions() -> void:
	_set_axis_action("move_left", -value.x)
	_set_axis_action("move_right", value.x)
	_set_axis_action("move_forward", -value.y)
	_set_axis_action("move_backward", value.y)


func _set_axis_action(action_name: String, strength: float) -> void:
	var magnitude: float = clampf(strength, 0.0, 1.0)
	if magnitude > 0.01:
		Input.action_press(action_name, magnitude)
	else:
		Input.action_release(action_name)


func _release_joystick() -> void:
	_pointer_id = -1
	_mouse_pressed = false
	_set_value(Vector2.ZERO)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_joystick()
