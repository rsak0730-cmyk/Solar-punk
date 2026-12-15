class_name HudSafeArea
extends RefCounted


static func get_margins(viewport_size: Vector2) -> Vector4:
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
