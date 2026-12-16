extends SceneTree


func _initialize() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var hud := FoundationHUD.new()
	root.add_child(hud)
	await process_frame
	var panel: EnergyManagementPanel = hud._energy_panel
	var state := {
		"time_of_day_hours": 12.5,
		"weather": "Clear",
		"generation_kw": 2.4,
		"consumption_kw": 0.8,
		"requested_consumption_kw": 1.1,
		"stored_energy_kwh": 3.2,
		"battery_capacity_kwh": 5.0,
		"sunlight_factor": 0.9,
		"wind_speed_mps": 6.0,
		"network_status": "Operational",
		"network_count": 1,
		"devices":
		[
			{
				"display_name": "Solar Panel",
				"role": EnergyContract.ROLE_SOLAR,
				"status": "Generating",
				"output_kw": 2.4,
			},
			{
				"display_name": "Smart Workbench",
				"role": EnergyContract.ROLE_CONSUMER,
				"powered": true,
				"power_kw": 0.8,
			},
		],
	}
	panel.update_state(state)
	var summary: String = panel.get_summary_text()
	var devices: String = panel.get_devices_text()
	var checks := {
		"summary shows live electrical values and units":
		summary.contains("Generation 2.40 kW") and summary.contains("3.20 / 5.00 kWh"),
		"summary includes weather, network and island time":
		summary.contains("Network: Operational") and summary.contains("12:30 · Clear"),
		"device list shows renewable output and powered consumer state":
		(
			devices.contains("Solar Panel · Generating")
			and devices.contains("Smart Workbench · POWER AVAILABLE")
		),
	}
	var failures := 0
	for description in checks:
		if checks[description]:
			continue
		failures += 1
		push_error("FAIL: %s" % description)
	hud.queue_free()
	if failures == 0:
		print("Energy management panel tests passed.")
	quit(failures)
