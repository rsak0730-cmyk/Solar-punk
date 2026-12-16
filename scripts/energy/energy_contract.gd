class_name EnergyContract
extends RefCounted

const ENERGY_SCHEMA_VERSION: int = 1
const SOLAR_PANEL_BUILDING_ID: StringName = &"solarworld.building.solar_panel"
const WIND_TURBINE_BUILDING_ID: StringName = &"solarworld.building.wind_turbine"
const BATTERY_BUILDING_ID: StringName = &"solarworld.building.battery"
const WIRELESS_RELAY_BUILDING_ID: StringName = &"solarworld.building.wireless_relay"
const SMART_WORKBENCH_BUILDING_ID: StringName = &"solarworld.building.smart_workbench"
const SMART_WORKBENCH_STATION_ID: StringName = &"solarworld.station.smart_workbench"

const ROLE_NONE: StringName = &"none"
const ROLE_SOLAR: StringName = &"solar_generator"
const ROLE_WIND: StringName = &"wind_generator"
const ROLE_BATTERY: StringName = &"battery"
const ROLE_RELAY: StringName = &"wireless_relay"
const ROLE_CONSUMER: StringName = &"consumer"

const WEATHER_CLEAR: StringName = &"clear"
const WEATHER_CLOUDY: StringName = &"cloudy"
const WEATHER_RAIN: StringName = &"rain"
const WEATHER_STORM: StringName = &"storm"


static func is_energy_role(role: StringName) -> bool:
	return role in [ROLE_SOLAR, ROLE_WIND, ROLE_BATTERY, ROLE_RELAY, ROLE_CONSUMER]


static func is_valid_weather(weather_id: StringName) -> bool:
	return weather_id in [WEATHER_CLEAR, WEATHER_CLOUDY, WEATHER_RAIN, WEATHER_STORM]
