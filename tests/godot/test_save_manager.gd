extends SceneTree

const SAVE_MANAGER_SCRIPT := preload("res://scripts/saving/save_manager.gd")

var _failures: int = 0
var _manager: Variant


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_manager = SAVE_MANAGER_SCRIPT.new()
	_manager.storage_root = "user://solarworld_test_saves_%d" % Time.get_ticks_usec()
	root.add_child(_manager)
	await process_frame
	_test_round_trip_and_backup_recovery()
	_test_version_zero_migration()
	_test_envelope_key_validation()
	_test_invalid_input_rejection()
	if _failures == 0:
		print("SaveManager tests passed.")
	else:
		push_error("SaveManager tests failed: %d" % _failures)
	quit(_failures)


func _test_round_trip_and_backup_recovery() -> void:
	var first_data: Dictionary = {
		"player": {"position": [1.25, 2.0, -3.5], "camera": {"mode": "third_person"}},
		"scene_id": "foundation_sandbox {braces}, colon: text with spaces",
	}
	var first_save: Dictionary = _manager.save_slot(1, first_data)
	_check(bool(first_save.get("ok", false)), "first save writes successfully")
	var first_load: Dictionary = _manager.load_slot(1)
	_check(bool(first_load.get("ok", false)), "first save reads successfully")
	_check(first_load.get("data", {}) == first_data, "round trip preserves JSON-compatible data")
	var second_data: Dictionary = {"player": {"position": [4.0, 1.0, 2.0]}}
	var second_save: Dictionary = _manager.save_slot(1, second_data)
	_check(bool(second_save.get("ok", false)), "second save writes successfully")
	var primary_path: String = _manager.storage_root.path_join("slot_01.json")
	var corrupt_file: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
	_check(corrupt_file != null, "primary save can be opened for corruption-recovery test")
	if corrupt_file != null:
		corrupt_file.store_string("{ not valid json")
		corrupt_file.close()
	var recovered: Dictionary = _manager.load_slot(1)
	_check(bool(recovered.get("ok", false)), "verified backup loads when primary is corrupt")
	_check(
		bool(recovered.get("recovered_from_backup", false)),
		"load result identifies backup recovery"
	)
	_check(recovered.get("data", {}) == first_data, "backup contains the previous committed save")


func _test_version_zero_migration() -> void:
	var legacy_data: Dictionary = {"player_position": [7.0, 8.0, 9.0], "legacy_note": "v0"}
	var payload: Dictionary = {
		"version": 0,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"data": legacy_data,
	}
	var envelope: Dictionary = {"payload": payload, "sha256": _checksum(payload)}
	var legacy_path: String = _manager.storage_root.path_join("slot_02.json")
	var legacy_file: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	_check(legacy_file != null, "legacy fixture can be written")
	if legacy_file == null:
		return
	legacy_file.store_string(JSON.stringify(envelope, "\t", true, true))
	legacy_file.close()
	var migrated: Dictionary = _manager.load_slot(2)
	_check(bool(migrated.get("ok", false)), "version zero save is accepted")
	_check(bool(migrated.get("needs_migration", false)), "migration is reported to the caller")
	var migrated_data: Dictionary = migrated.get("data", {})
	_check(
		migrated_data.get("player", {}).get("position", []) == [7.0, 8.0, 9.0],
		"legacy player position is moved into the current schema"
	)
	_check(not migrated_data.has("player_position"), "legacy root field is removed")


func _test_envelope_key_validation() -> void:
	var payload: Dictionary = {
		"version": 1,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"data": {"envelope": "payload-last"},
	}
	var payload_last_path: String = _manager.storage_root.path_join("slot_03.json")
	var payload_last_file: FileAccess = FileAccess.open(payload_last_path, FileAccess.WRITE)
	_check(payload_last_file != null, "payload-last fixture can be written")
	if payload_last_file == null:
		return
	payload_last_file.store_string(
		(
			'{"sha256":"%s","payload":%s}'
			% [_checksum(payload), JSON.stringify(payload, "", true, true)]
		)
	)
	payload_last_file.close()
	var payload_last_load: Dictionary = _manager.load_slot(3)
	_check(
		bool(payload_last_load.get("ok", false)),
		"checksum verification accepts the payload field in any unique key order"
	)

	var tampered_payload: Dictionary = payload.duplicate(true)
	tampered_payload["data"]["envelope"] = "tampered"
	var checksum_mismatch_json: String = JSON.stringify(
		{"payload": tampered_payload, "sha256": _checksum(payload)}, "\t", true, true
	)
	var tampered_file: FileAccess = FileAccess.open(payload_last_path, FileAccess.WRITE)
	_check(tampered_file != null, "checksum-mismatch fixture can be written")
	if tampered_file != null:
		tampered_file.store_string(checksum_mismatch_json)
		tampered_file.close()
	var checksum_mismatch_load: Dictionary = _manager.load_slot(3)
	_check(
		not bool(checksum_mismatch_load.get("ok", false)),
		"payload edits without a matching checksum are rejected"
	)

	tampered_payload["data"]["envelope"] = "unverified"
	var duplicate_key_json: String = (
		'{"payload":%s,"payload":%s,"sha256":"%s"}'
		% [
			JSON.stringify(payload, "", true, true),
			JSON.stringify(tampered_payload, "", true, true),
			_checksum(payload),
		]
	)
	var duplicate_file: FileAccess = FileAccess.open(payload_last_path, FileAccess.WRITE)
	_check(duplicate_file != null, "duplicate-key fixture can be written")
	if duplicate_file != null:
		duplicate_file.store_string(duplicate_key_json)
		duplicate_file.close()
	var duplicate_load: Dictionary = _manager.load_slot(3)
	_check(
		not bool(duplicate_load.get("ok", false)),
		"duplicate top-level keys cannot bypass the payload checksum"
	)


func _test_invalid_input_rejection() -> void:
	var invalid_slot: Dictionary = _manager.save_slot(0, {"ok": true})
	_check(not bool(invalid_slot.get("ok", false)), "out-of-range slot is rejected")
	var non_json_data: Dictionary = _manager.save_slot(3, {"bad": INF})
	_check(not bool(non_json_data.get("ok", false)), "non-finite number is rejected before writing")


func _checksum(payload: Dictionary) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(payload, "", true, true).to_utf8_buffer())
	return context.finish().hex_encode()


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
