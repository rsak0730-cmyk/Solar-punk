class_name RenewableEnvironment
extends RefCounted

const SAVE_SCHEMA_VERSION: int = 1
const DAY_LENGTH_SECONDS: float = 600.0
const WEATHER_PERIOD_SECONDS: float = 90.0
const MAX_ELAPSED_SECONDS: float = 315360000.0
const MAX_WEATHER_EPOCH: int = 10000000

var _island_seed: int = 1
var _elapsed_seconds: float = DAY_LENGTH_SECONDS * 0.5
var _weather_elapsed_seconds: float = 0.0
var _weather_epoch: int = 0
var _weather_id: StringName = EnergyContract.WEATHER_CLEAR


func configure(island_seed: int) -> void:
	_island_seed = island_seed
	_elapsed_seconds = DAY_LENGTH_SECONDS * 0.5
	_weather_elapsed_seconds = 0.0
	_weather_epoch = 0
	_weather_id = EnergyContract.WEATHER_CLEAR


func advance(delta_seconds: float) -> bool:
	if not is_finite(delta_seconds) or delta_seconds <= 0.0:
		return false
	var previous_elapsed: float = _elapsed_seconds
	var previous_weather: StringName = _weather_id
	_elapsed_seconds = minf(_elapsed_seconds + delta_seconds, MAX_ELAPSED_SECONDS)
	_weather_elapsed_seconds += delta_seconds
	while _weather_elapsed_seconds >= WEATHER_PERIOD_SECONDS:
		_weather_elapsed_seconds -= WEATHER_PERIOD_SECONDS
		_weather_epoch += 1
		_roll_weather()
	return previous_elapsed != _elapsed_seconds or previous_weather != _weather_id


func get_time_of_day_hours() -> float:
	return fposmod(_elapsed_seconds, DAY_LENGTH_SECONDS) / DAY_LENGTH_SECONDS * 24.0


func get_daylight_factor() -> float:
	var hour: float = get_time_of_day_hours()
	if hour <= 6.0 or hour >= 18.0:
		return 0.0
	return maxf(0.0, sin(PI * (hour - 6.0) / 12.0))


func get_solar_weather_multiplier() -> float:
	match _weather_id:
		EnergyContract.WEATHER_CLEAR:
			return 1.0
		EnergyContract.WEATHER_CLOUDY:
			return 0.68
		EnergyContract.WEATHER_RAIN:
			return 0.42
		EnergyContract.WEATHER_STORM:
			return 0.20
	return 0.0


func get_solar_irradiance(ambient_sunlight: float, local_sunlight: float = 1.0) -> float:
	if not is_finite(ambient_sunlight) or not is_finite(local_sunlight):
		return 0.0
	return clampf(
		(
			get_daylight_factor()
			* get_solar_weather_multiplier()
			* clampf(ambient_sunlight, 0.0, 1.0)
			* clampf(local_sunlight, 0.0, 1.0)
		),
		0.0,
		1.0
	)


func get_wind_speed_mps() -> float:
	var base_speed: float
	var gust_amplitude: float
	match _weather_id:
		EnergyContract.WEATHER_CLEAR:
			base_speed = 4.2
			gust_amplitude = 0.7
		EnergyContract.WEATHER_CLOUDY:
			base_speed = 6.4
			gust_amplitude = 1.0
		EnergyContract.WEATHER_RAIN:
			base_speed = 9.0
			gust_amplitude = 1.3
		EnergyContract.WEATHER_STORM:
			base_speed = 20.5
			gust_amplitude = 3.0
		_:
			base_speed = 0.0
			gust_amplitude = 0.0
	var phase: float = _elapsed_seconds * 0.037 + float(posmod(_island_seed, 997)) * 0.013
	return clampf(base_speed + sin(phase) * gust_amplitude, 0.0, 24.0)


func get_wind_direction() -> Vector2:
	var phase: float = _elapsed_seconds * 0.004 + float(posmod(_island_seed, 991)) * 0.01
	return Vector2(cos(phase), sin(phase)).normalized()


func get_weather_id() -> StringName:
	return _weather_id


func get_weather_name() -> String:
	match _weather_id:
		EnergyContract.WEATHER_CLEAR:
			return "Clear"
		EnergyContract.WEATHER_CLOUDY:
			return "Cloudy"
		EnergyContract.WEATHER_RAIN:
			return "Rain"
		EnergyContract.WEATHER_STORM:
			return "Storm"
	return "Unknown"


func serialize_state() -> Dictionary:
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"island_seed": _island_seed,
		"elapsed_seconds": _elapsed_seconds,
		"weather_elapsed_seconds": _weather_elapsed_seconds,
		"weather_epoch": _weather_epoch,
		"weather_id": str(_weather_id),
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var raw_schema: Variant = state.get("schema_version", null)
	var raw_seed: Variant = state.get("island_seed", null)
	var raw_elapsed: Variant = state.get("elapsed_seconds", null)
	var raw_weather_elapsed: Variant = state.get("weather_elapsed_seconds", null)
	var raw_epoch: Variant = state.get("weather_epoch", null)
	var raw_weather: Variant = state.get("weather_id", null)
	return (
		_is_integer(raw_schema)
		and int(raw_schema) == SAVE_SCHEMA_VERSION
		and _is_integer(raw_seed)
		and int(raw_seed) == _island_seed
		and _is_number(raw_elapsed)
		and float(raw_elapsed) >= 0.0
		and float(raw_elapsed) <= MAX_ELAPSED_SECONDS
		and _is_number(raw_weather_elapsed)
		and float(raw_weather_elapsed) >= 0.0
		and float(raw_weather_elapsed) < WEATHER_PERIOD_SECONDS
		and _is_integer(raw_epoch)
		and int(raw_epoch) >= 0
		and int(raw_epoch) <= MAX_WEATHER_EPOCH
		and (typeof(raw_weather) == TYPE_STRING or typeof(raw_weather) == TYPE_STRING_NAME)
		and EnergyContract.is_valid_weather(StringName(str(raw_weather)))
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	_elapsed_seconds = float(state["elapsed_seconds"])
	_weather_elapsed_seconds = float(state["weather_elapsed_seconds"])
	_weather_epoch = int(state["weather_epoch"])
	_weather_id = StringName(state["weather_id"])
	return true


func _roll_weather() -> void:
	var rng := RandomNumberGenerator.new()
	var deterministic_seed: int = (
		(abs(_island_seed) + (_weather_epoch + 1) * 104729) % 9007199254740000
	)
	rng.seed = deterministic_seed
	var roll: int = rng.randi_range(0, 99)
	if roll < 45:
		_weather_id = EnergyContract.WEATHER_CLEAR
	elif roll < 75:
		_weather_id = EnergyContract.WEATHER_CLOUDY
	elif roll < 95:
		_weather_id = EnergyContract.WEATHER_RAIN
	else:
		_weather_id = EnergyContract.WEATHER_STORM


func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number


func _is_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))
