extends CanvasLayer

signal look_dragged(delta: Vector2)
signal action_activated(action_name: String)

@export var force_visible_for_testing: bool = false

var _root: Control
var _look_zone: Control
var _joystick: SolarVirtualJoystick
var _look_pointer_id: int = -1
var _look_mouse_dragging: bool = false
var _last_look_position: Vector2 = Vector2.ZERO
var _action_button_layouts: Array[Dictionary] = []
var _safe_margins: Vector4 = Vector4.ZERO
var _layout_scale: float = 1.0


func _ready() -> void:
	add_to_group("mobile_controls")
	_build_controls()
	_root.visible = force_visible_for_testing or _is_touch_platform()
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()


func _build_controls() -> void:
	_root = Control.new()
	_root.name = "MobileControlsRoot"
	_root.accessibility_name = "Mobile gameplay controls"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_look_zone()
	_build_joystick()
	_add_action_button("JUMP", "jump", true, Vector2(92.0, 92.0), 92.0, 24.0)
	_add_action_button("USE", "interact", false, Vector2(76.0, 76.0), 200.0, 42.0)
	_add_action_button("SPRINT", "sprint", true, Vector2(84.0, 76.0), 132.0, 128.0)
	_add_action_button("BUILD", "build_mode", false, Vector2(80.0, 68.0), 280.0, 46.0)
	_add_action_button("VIEW", "camera_toggle", false, Vector2(76.0, 64.0), 24.0, 18.0, true)
	_add_action_button("FARM", "farm_panel", false, Vector2(76.0, 64.0), 24.0, 96.0, true)


func _build_look_zone() -> void:
	_look_zone = Control.new()
	_look_zone.name = "CameraLookZone"
	_look_zone.accessibility_name = "Camera look area"
	_look_zone.accessibility_description = "Drag on the right side of the screen to look around."
	_look_zone.focus_mode = Control.FOCUS_ACCESSIBILITY
	_look_zone.anchor_left = 0.5
	_look_zone.anchor_top = 0.0
	_look_zone.anchor_right = 1.0
	_look_zone.anchor_bottom = 1.0
	_look_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_look_zone)
	_look_zone.gui_input.connect(_on_look_zone_input)


func _build_joystick() -> void:
	_joystick = SolarVirtualJoystick.new()
	_joystick.name = "MovementJoystick"
	_joystick.accessibility_name = "Movement joystick"
	_joystick.accessibility_description = "Touch and drag to move."
	_joystick.focus_mode = Control.FOCUS_ACCESSIBILITY
	_joystick.anchor_left = 0.0
	_joystick.anchor_top = 1.0
	_joystick.anchor_right = 0.0
	_joystick.anchor_bottom = 1.0
	_root.add_child(_joystick)


func _add_action_button(
	label: String,
	action_name: String,
	hold_action: bool,
	button_size: Vector2,
	right_margin: float,
	bottom_margin: float,
	top_aligned: bool = false
) -> void:
	var button := Button.new()
	button.text = label
	button.accessibility_name = _action_accessibility_name(action_name)
	button.accessibility_description = _action_accessibility_description(action_name)
	button.custom_minimum_size = button_size
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_color_override("font_color", Color(0.95, 1.0, 0.94, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	button.add_theme_font_size_override("font_size", 16)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	_root.add_child(button)
	button.button_down.connect(_on_action_button_down.bind(action_name, hold_action))
	button.button_up.connect(_on_action_button_up.bind(action_name, hold_action))
	(
		_action_button_layouts
		. append(
			{
				"button": button,
				"size": button_size,
				"right_margin": right_margin,
				"bottom_margin": bottom_margin,
				"top_aligned": top_aligned,
			}
		)
	)


func _layout_controls() -> void:
	if not is_instance_valid(_root) or not is_instance_valid(_joystick):
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	_layout_scale = clampf(viewport_size.y / 720.0, 0.75, 1.25)
	_safe_margins = _get_safe_area_margins(viewport_size)
	var joystick_size: float = 176.0 * _layout_scale
	_joystick.custom_minimum_size = Vector2.ONE * joystick_size
	_joystick.offset_left = _safe_margins.x + 24.0 * _layout_scale
	_joystick.offset_top = -_safe_margins.w - joystick_size - 24.0 * _layout_scale
	_joystick.offset_right = _joystick.offset_left + joystick_size
	_joystick.offset_bottom = -_safe_margins.w - 24.0 * _layout_scale
	for layout in _action_button_layouts:
		var button: Button = layout["button"]
		var button_rect: Rect2 = get_action_button_rect(
			viewport_size,
			_safe_margins,
			layout["size"],
			float(layout["right_margin"]),
			float(layout["bottom_margin"]),
			bool(layout["top_aligned"])
		)
		button.custom_minimum_size = button_rect.size
		button.add_theme_font_size_override("font_size", maxi(12, roundi(16.0 * _layout_scale)))
		button.anchor_left = 0.0
		button.anchor_right = 0.0
		button.anchor_top = 0.0
		button.anchor_bottom = 0.0
		button.offset_left = button_rect.position.x
		button.offset_top = button_rect.position.y
		button.offset_right = button_rect.end.x
		button.offset_bottom = button_rect.end.y


func get_action_button_rect(
	viewport_size: Vector2,
	safe_margins: Vector4,
	base_size: Vector2,
	right_margin: float,
	vertical_margin: float,
	top_aligned: bool
) -> Rect2:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Rect2()
	var scale: float = clampf(viewport_size.y / 720.0, 0.75, 1.25)
	var button_size: Vector2 = base_size * scale
	var left: float = viewport_size.x - button_size.x - safe_margins.z - right_margin * scale
	var top: float = (
		safe_margins.y + vertical_margin * scale
		if top_aligned
		else viewport_size.y - button_size.y - safe_margins.w - vertical_margin * scale
	)
	return Rect2(Vector2(left, top), button_size)


func _get_safe_area_margins(viewport_size: Vector2) -> Vector4:
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	if screen_size.x <= 0 or screen_size.y <= 0 or safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return Vector4.ZERO
	var left: float = clampf(float(safe_area.position.x) / float(screen_size.x), 0.0, 0.25)
	var top: float = clampf(float(safe_area.position.y) / float(screen_size.y), 0.0, 0.25)
	var right: float = clampf(
		float(screen_size.x - safe_area.position.x - safe_area.size.x) / float(screen_size.x),
		0.0,
		0.25
	)
	var bottom: float = clampf(
		float(screen_size.y - safe_area.position.y - safe_area.size.y) / float(screen_size.y),
		0.0,
		0.25
	)
	return Vector4(
		left * viewport_size.x,
		top * viewport_size.y,
		right * viewport_size.x,
		bottom * viewport_size.y
	)


func _on_action_button_down(action_name: String, hold_action: bool) -> void:
	if hold_action:
		Input.action_press(action_name)
	else:
		action_activated.emit(action_name)


func _on_action_button_up(action_name: String, hold_action: bool) -> void:
	if hold_action:
		Input.action_release(action_name)


func _on_look_zone_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _look_pointer_id == -1:
			_look_pointer_id = event.index
			_last_look_position = event.position
		elif not event.pressed and event.index == _look_pointer_id:
			_look_pointer_id = -1
	elif event is InputEventScreenDrag and event.index == _look_pointer_id:
		_emit_look_delta(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_look_mouse_dragging = event.pressed
		_last_look_position = event.position
	elif event is InputEventMouseMotion and _look_mouse_dragging:
		_emit_look_delta(event.position)


func _emit_look_delta(position: Vector2) -> void:
	var delta: Vector2 = position - _last_look_position
	_last_look_position = position
	if not delta.is_zero_approx():
		look_dragged.emit(delta)


func _action_accessibility_name(action_name: String) -> String:
	match action_name:
		"jump":
			return "Jump"
		"interact":
			return "Use"
		"sprint":
			return "Sprint"
		"build_mode":
			return "Building mode"
		"camera_toggle":
			return "Camera view"
		"farm_panel":
			return "Farm panel"
	return action_name.replace("_", " ").capitalize()


func _action_accessibility_description(action_name: String) -> String:
	match action_name:
		"jump":
			return "Hold to jump."
		"interact":
			return "Use the currently targeted nearby object."
		"sprint":
			return "Hold to sprint while moving."
		"build_mode":
			return "Open or close building mode."
		"camera_toggle":
			return "Switch between camera views."
		"farm_panel":
			return "Open or close the farm panel."
	return "Activates the %s action." % action_name.replace("_", " ")


func _is_touch_platform() -> bool:
	return (
		OS.get_name() == "Android"
		or OS.get_name() == "iOS"
		or DisplayServer.is_touchscreen_available()
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for action_name in [
			"move_left",
			"move_right",
			"move_forward",
			"move_backward",
			"jump",
			"sprint",
			"interact",
			"camera_toggle",
			"farm_panel"
		]:
			Input.action_release(action_name)
