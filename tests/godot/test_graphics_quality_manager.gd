extends SceneTree

const GRAPHICS_MANAGER_SCRIPT := preload("res://scripts/graphics/graphics_quality_manager.gd")

var _failures: int = 0
var _manager: Variant


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_manager = GRAPHICS_MANAGER_SCRIPT.new()
	root.add_child(_manager)
	await process_frame
	_check(_manager.set_quality_mode("low"), "Low profile can be selected")
	_check(_manager.active_profile == "low", "Low selection updates the active profile")
	_check(
		is_equal_approx(_manager.get_viewport().scaling_3d_scale, 0.70),
		"Low profile applies render scale"
	)
	_check(_manager.set_quality_mode("high"), "High profile can be selected")
	_check(_manager.active_profile == "high", "High selection updates the active profile")
	_check(
		is_equal_approx(_manager.get_viewport().scaling_3d_scale, 1.0),
		"High profile restores full render scale"
	)
	_check(not _manager.set_quality_mode("unsupported"), "Unknown profile names are rejected")
	_check(_manager.set_quality_mode("adaptive"), "Adaptive mode can be selected")
	_check(_manager.is_assessing, "Adaptive mode begins a non-blocking performance assessment")
	if _failures == 0:
		print("GraphicsQualityManager tests passed.")
	else:
		push_error("GraphicsQualityManager tests failed: %d" % _failures)
	_manager.queue_free()
	quit(_failures)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
