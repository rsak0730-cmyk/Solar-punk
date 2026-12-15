extends Node

signal quality_changed(requested_mode: String, active_profile: String)
signal performance_assessment_completed(profile: String, p90_frame_ms: float)
signal memory_pressure_received(level: int)

const SETTINGS_PATH: String = "user://solarworld_settings.cfg"
const PROFILE_NAMES: Array[String] = ["low", "medium", "high"]
const MODES: Array[String] = ["adaptive", "high", "medium", "low"]
const BENCHMARK_WARMUP_SECONDS: float = 0.6
const BENCHMARK_DURATION_SECONDS: float = 3.0
const EVALUATION_WINDOW_SECONDS: float = 5.0
const ADAPTIVE_FRAME_BUDGET_SECONDS: float = 1.0 / 30.0
const UPGRADE_FRAME_BUDGET_RATIO: float = 0.68
const DOWNGRADE_WINDOWS_REQUIRED: int = 2
const UPGRADE_WINDOWS_REQUIRED: int = 6
const CHANGE_COOLDOWN_SECONDS: float = 12.0
const HIGH_MEMORY_WARNING_BYTES: int = 650 * 1024 * 1024

const PROFILE_SETTINGS: Dictionary = {
	"low":
	{
		"render_scale": 0.70,
		"msaa": Viewport.MSAA_DISABLED,
		"shadows_enabled": false,
		"shadow_distance": 24.0,
		"particle_ratio": 0.40,
		"foliage_ratio": 0.45,
		"disable_fog": true,
	},
	"medium":
	{
		"render_scale": 0.85,
		"msaa": Viewport.MSAA_2X,
		"shadows_enabled": true,
		"shadow_distance": 48.0,
		"particle_ratio": 0.70,
		"foliage_ratio": 0.72,
		"disable_fog": false,
	},
	"high":
	{
		"render_scale": 1.0,
		"msaa": Viewport.MSAA_4X,
		"shadows_enabled": true,
		"shadow_distance": 85.0,
		"particle_ratio": 1.0,
		"foliage_ratio": 1.0,
		"disable_fog": false,
	},
}

var requested_mode: String = "adaptive"
var active_profile: String = "medium"
var device_info: Dictionary = {}
var last_p90_frame_ms: float = 0.0
var is_assessing: bool = false
var thermal_pressure_level: int = 0

var _assessment_elapsed: float = 0.0
var _assessment_samples: Array[float] = []
var _window_elapsed: float = 0.0
var _window_samples: Array[float] = []
var _bad_windows: int = 0
var _good_windows: int = 0
var _seconds_since_profile_change: float = CHANGE_COOLDOWN_SECONDS
var _memory_pressure_pending: bool = false
var _shadow_defaults: Dictionary = {}
var _particle_defaults: Dictionary = {}
var _foliage_defaults: Dictionary = {}
var _fog_defaults: Dictionary = {}


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	device_info = _collect_device_info()
	_load_user_preference()
	if requested_mode == "adaptive":
		active_profile = "medium"
		_apply_profile(active_profile)
		_begin_assessment()
	else:
		active_profile = requested_mode
		_apply_profile(active_profile)
	quality_changed.emit(requested_mode, active_profile)


func _on_node_added(node: Node) -> void:
	if (
		node.is_in_group("quality_shadow_lights")
		or node.is_in_group("quality_particles")
		or node.is_in_group("quality_foliage")
		or node.is_in_group("quality_environment")
	):
		call_deferred("_apply_profile", active_profile)


func _process(delta: float) -> void:
	_seconds_since_profile_change += delta
	if is_assessing:
		_assessment_elapsed += delta
		if _assessment_elapsed >= BENCHMARK_WARMUP_SECONDS:
			_assessment_samples.append(delta)
		if _assessment_elapsed >= BENCHMARK_DURATION_SECONDS:
			_finish_assessment()
	if requested_mode != "adaptive" or is_assessing:
		return
	_window_elapsed += delta
	_window_samples.append(delta)
	if _window_elapsed >= EVALUATION_WINDOW_SECONDS:
		_evaluate_performance_window()


func set_quality_mode(mode_name: String) -> bool:
	var normalized: String = mode_name.to_lower()
	if not MODES.has(normalized):
		return false
	requested_mode = normalized
	_save_user_preference()
	_bad_windows = 0
	_good_windows = 0
	if requested_mode == "adaptive":
		active_profile = "medium"
		_apply_profile(active_profile)
		_begin_assessment()
	else:
		is_assessing = false
		active_profile = requested_mode
		_apply_profile(active_profile)
		quality_changed.emit(requested_mode, active_profile)
	return true


func get_status() -> Dictionary:
	var frame_ms: float = last_p90_frame_ms
	return {
		"requested_mode": requested_mode,
		"active_profile": active_profile,
		"p90_frame_ms": frame_ms,
		"is_assessing": is_assessing,
		"device_info": device_info.duplicate(true),
		"thermal_pressure_level": thermal_pressure_level,
		"process_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
	}


func notify_memory_pressure(level: int = 1) -> void:
	var clamped_level: int = clampi(level, 0, 2)
	if clamped_level == 0:
		_memory_pressure_pending = false
		return
	_memory_pressure_pending = true
	memory_pressure_received.emit(clamped_level)
	if requested_mode == "adaptive":
		_step_profile_down()
		_seconds_since_profile_change = 0.0
		_memory_pressure_pending = false


func notify_thermal_pressure(level: int) -> void:
	thermal_pressure_level = clampi(level, 0, 2)
	if thermal_pressure_level >= 2 and requested_mode == "adaptive":
		_step_profile_down()
		_seconds_since_profile_change = 0.0


func clear_thermal_pressure() -> void:
	thermal_pressure_level = 0


func _begin_assessment() -> void:
	_assessment_elapsed = 0.0
	_assessment_samples.clear()
	is_assessing = true
	_window_elapsed = 0.0
	_window_samples.clear()


func _finish_assessment() -> void:
	is_assessing = false
	var p90_seconds: float = _percentile(_assessment_samples, 0.90)
	last_p90_frame_ms = p90_seconds * 1000.0
	var selected_profile: String
	if p90_seconds <= 1.0 / 55.0:
		selected_profile = "high"
	elif p90_seconds <= 1.0 / 30.0:
		selected_profile = "medium"
	else:
		selected_profile = "low"
	var process_memory: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var available_memory: int = int(device_info.get("available_memory_bytes", 0))
	if (
		process_memory >= HIGH_MEMORY_WARNING_BYTES
		or (available_memory > 0 and available_memory < 900 * 1024 * 1024)
	):
		selected_profile = _lower_profile(selected_profile)
	if thermal_pressure_level >= 2:
		selected_profile = "low"
	_set_active_profile(selected_profile)
	performance_assessment_completed.emit(active_profile, last_p90_frame_ms)
	_window_elapsed = 0.0
	_window_samples.clear()


func _evaluate_performance_window() -> void:
	var p90_seconds: float = _percentile(_window_samples, 0.90)
	last_p90_frame_ms = p90_seconds * 1000.0
	_window_elapsed = 0.0
	_window_samples.clear()
	if thermal_pressure_level >= 2 or _memory_pressure_pending:
		_step_profile_down()
		_memory_pressure_pending = false
		_seconds_since_profile_change = 0.0
		return
	var process_memory: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var over_frame_budget: bool = p90_seconds > ADAPTIVE_FRAME_BUDGET_SECONDS * 1.08
	var memory_warning: bool = process_memory >= HIGH_MEMORY_WARNING_BYTES
	if thermal_pressure_level > 0 and not over_frame_budget and not memory_warning:
		_good_windows = 0
		_bad_windows = 0
		return
	if over_frame_budget or memory_warning:
		_bad_windows += 1
		_good_windows = 0
		if _bad_windows >= DOWNGRADE_WINDOWS_REQUIRED:
			_step_profile_down()
			_bad_windows = 0
			_seconds_since_profile_change = 0.0
	elif p90_seconds < ADAPTIVE_FRAME_BUDGET_SECONDS * UPGRADE_FRAME_BUDGET_RATIO:
		_good_windows += 1
		_bad_windows = 0
		if (
			_good_windows >= UPGRADE_WINDOWS_REQUIRED
			and _seconds_since_profile_change >= CHANGE_COOLDOWN_SECONDS
		):
			_step_profile_up()
			_good_windows = 0
			_seconds_since_profile_change = 0.0
	else:
		_bad_windows = 0
		_good_windows = 0


func _set_active_profile(profile_name: String) -> void:
	if not PROFILE_SETTINGS.has(profile_name) or active_profile == profile_name:
		return
	active_profile = profile_name
	_apply_profile(active_profile)
	quality_changed.emit(requested_mode, active_profile)


func _step_profile_down() -> void:
	var index: int = PROFILE_NAMES.find(active_profile)
	if index > 0:
		_set_active_profile(PROFILE_NAMES[index - 1])


func _step_profile_up() -> void:
	var index: int = PROFILE_NAMES.find(active_profile)
	if index >= 0 and index < PROFILE_NAMES.size() - 1:
		_set_active_profile(PROFILE_NAMES[index + 1])


func _lower_profile(profile_name: String) -> String:
	var index: int = PROFILE_NAMES.find(profile_name)
	return PROFILE_NAMES[maxi(index - 1, 0)]


func _apply_profile(profile_name: String) -> void:
	var profile: Dictionary = PROFILE_SETTINGS.get(profile_name, PROFILE_SETTINGS["medium"])
	var viewport: Viewport = get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = float(profile["render_scale"])
		viewport.msaa_3d = int(profile["msaa"])
	for light in get_tree().get_nodes_in_group("quality_shadow_lights"):
		var directional_light: DirectionalLight3D = light as DirectionalLight3D
		if directional_light == null:
			continue
		var light_id: int = directional_light.get_instance_id()
		if not _shadow_defaults.has(light_id):
			_shadow_defaults[light_id] = {
				"enabled": directional_light.shadow_enabled,
				"distance": directional_light.directional_shadow_max_distance,
			}
		var defaults: Dictionary = _shadow_defaults[light_id]
		directional_light.shadow_enabled = (
			bool(defaults["enabled"]) and bool(profile["shadows_enabled"])
		)
		directional_light.directional_shadow_max_distance = minf(
			float(defaults["distance"]), float(profile["shadow_distance"])
		)
	for particles in get_tree().get_nodes_in_group("quality_particles"):
		var gpu_particles: GPUParticles3D = particles as GPUParticles3D
		if gpu_particles == null:
			continue
		var particle_id: int = gpu_particles.get_instance_id()
		if not _particle_defaults.has(particle_id):
			_particle_defaults[particle_id] = gpu_particles.amount_ratio
		gpu_particles.amount_ratio = minf(
			float(_particle_defaults[particle_id]), float(profile["particle_ratio"])
		)
	for foliage in get_tree().get_nodes_in_group("quality_foliage"):
		var foliage_instance: GeometryInstance3D = foliage as GeometryInstance3D
		if foliage_instance == null:
			continue
		var foliage_id: int = foliage_instance.get_instance_id()
		if not _foliage_defaults.has(foliage_id) and foliage_instance.visibility_range_end > 0.0:
			_foliage_defaults[foliage_id] = foliage_instance.visibility_range_end
		if _foliage_defaults.has(foliage_id):
			foliage_instance.visibility_range_end = (
				float(_foliage_defaults[foliage_id]) * float(profile["foliage_ratio"])
			)
	for environment_node in get_tree().get_nodes_in_group("quality_environment"):
		var world_environment: WorldEnvironment = environment_node as WorldEnvironment
		if world_environment == null or world_environment.environment == null:
			continue
		var environment_id: int = world_environment.environment.get_instance_id()
		if not _fog_defaults.has(environment_id):
			_fog_defaults[environment_id] = world_environment.environment.fog_enabled
		world_environment.environment.fog_enabled = (
			false if bool(profile["disable_fog"]) else bool(_fog_defaults[environment_id])
		)
	quality_changed.emit(requested_mode, active_profile)


func _percentile(samples: Array[float], percentile: float) -> float:
	if samples.is_empty():
		return 0.0
	var ordered: Array[float] = samples.duplicate()
	ordered.sort()
	var index: int = clampi(int(ceil((ordered.size() - 1) * percentile)), 0, ordered.size() - 1)
	return ordered[index]


func _collect_device_info() -> Dictionary:
	var physical_memory: int = 0
	var free_memory: int = 0
	var available_memory: int = 0
	if OS.has_method("get_memory_info"):
		var memory_info: Variant = OS.call("get_memory_info")
		if memory_info is Dictionary:
			physical_memory = int(memory_info.get("physical", 0))
			free_memory = int(memory_info.get("free", 0))
			available_memory = int(memory_info.get("available", free_memory))
	var supported_texture_compression: Array[String] = []
	for feature_name in ["s3tc", "rgtc", "bptc", "etc", "etc2", "astc", "astc_hdr"]:
		if RenderingServer.has_os_feature(feature_name):
			supported_texture_compression.append(feature_name)
	var current_renderer: String = RenderingServer.get_current_rendering_method()
	var graphics_features: Dictionary = {
		"rendering_method": current_renderer,
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter_type": int(RenderingServer.get_video_adapter_type()),
		"adapter_api_version": RenderingServer.get_video_adapter_api_version(),
		"texture_compression": supported_texture_compression,
	}
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	return {
		"os": OS.get_name(),
		"processor": OS.get_processor_name(),
		"cpu_cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"renderer": current_renderer,
		"configured_renderer":
		str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown")),
		"graphics_features": graphics_features,
		"screen_width": screen_size.x,
		"screen_height": screen_size.y,
		"physical_memory_bytes": physical_memory,
		"free_memory_bytes": free_memory,
		"available_memory_bytes": available_memory,
		"process_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
	}


func _load_user_preference() -> void:
	var settings := ConfigFile.new()
	if settings.load(SETTINGS_PATH) != OK:
		return
	var saved_mode: String = (
		str(settings.get_value("graphics", "quality_mode", "adaptive")).to_lower()
	)
	if MODES.has(saved_mode):
		requested_mode = saved_mode


func _save_user_preference() -> void:
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("graphics", "quality_mode", requested_mode)
	var error: Error = settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Could not persist graphics preference: %s" % error_string(error))
