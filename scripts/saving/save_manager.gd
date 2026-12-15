extends Node

signal save_completed(slot: int, saved_at_unix: int)
signal save_failed(slot: int, message: String)
signal save_recovered(slot: int, source_path: String, reason: String)

const SAVE_VERSION: int = 1
const MAX_SAVE_SLOTS: int = 3
const DEFAULT_STORAGE_ROOT: String = "user://saves"
const DEFAULT_AUTOSAVE_INTERVAL_SECONDS: float = 60.0
const MAX_JSON_DEPTH: int = 64

var storage_root: String = DEFAULT_STORAGE_ROOT
var active_slot: int = 1
var autosave_interval_seconds: float = DEFAULT_AUTOSAVE_INTERVAL_SECONDS
var autosave_enabled: bool = true
var has_unsaved_changes: bool = false

var _snapshot_provider: Callable = Callable()
var _autosave_elapsed: float = 0.0
var _last_saved_unix: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not autosave_enabled or not has_unsaved_changes or not _snapshot_provider.is_valid():
		return
	_autosave_elapsed += delta
	if _autosave_elapsed < autosave_interval_seconds:
		return
	_autosave_elapsed = 0.0
	var snapshot: Variant = _snapshot_provider.call()
	if not snapshot is Dictionary:
		_save_error(active_slot, "Autosave provider must return a Dictionary.")
		return
	var result: Dictionary = save_slot(active_slot, snapshot)
	if bool(result.get("ok", false)):
		has_unsaved_changes = false


func set_active_slot(slot: int) -> bool:
	if not _is_valid_slot(slot):
		return false
	active_slot = slot
	return true


func set_snapshot_provider(provider: Callable) -> void:
	_snapshot_provider = provider


func set_autosave_enabled(enabled: bool) -> void:
	autosave_enabled = enabled
	_autosave_elapsed = 0.0


func set_autosave_interval(seconds: float) -> void:
	autosave_interval_seconds = maxf(10.0, seconds)
	_autosave_elapsed = 0.0


func mark_dirty() -> void:
	has_unsaved_changes = true


func save_current() -> Dictionary:
	if not _snapshot_provider.is_valid():
		return _save_error(active_slot, "No save snapshot provider has been registered.")
	var snapshot: Variant = _snapshot_provider.call()
	if not snapshot is Dictionary:
		return _save_error(active_slot, "Save snapshot provider must return a Dictionary.")
	return save_slot(active_slot, snapshot)


func save_slot(slot: int, data: Dictionary) -> Dictionary:
	if not _is_valid_slot(slot):
		return _save_error(slot, "Save slot must be between 1 and %d." % MAX_SAVE_SLOTS)
	if not _is_json_value(data, 0):
		return _save_error(slot, "Save data contains a value that JSON cannot represent.")
	var directory_path: String = ProjectSettings.globalize_path(storage_root)
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(directory_path)
	if directory_error != OK:
		return _save_error(
			slot, "Could not create save directory: %s" % error_string(directory_error)
		)
	var timestamp: int = int(Time.get_unix_time_from_system())
	var payload: Dictionary = {
		"version": SAVE_VERSION,
		"saved_at_unix": timestamp,
		"data": data,
	}
	var envelope: Dictionary = {
		"payload": payload,
		"sha256": _checksum(payload),
	}
	var serialized: String = JSON.stringify(envelope, "\t", true, true)
	var main_path: String = _slot_path(slot)
	var temp_path: String = main_path + ".tmp"
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return _save_error(
			slot,
			"Could not open temporary save file: %s" % error_string(FileAccess.get_open_error())
		)
	file.store_string(serialized)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		_remove_file_if_present(temp_path)
		return _save_error(slot, "Could not flush save file: %s" % error_string(write_error))
	var replace_error: Error = _replace_with_backup(main_path, temp_path, _backup_path(slot))
	if replace_error != OK:
		_remove_file_if_present(temp_path)
		return _save_error(
			slot, "Could not safely replace save file: %s" % error_string(replace_error)
		)
	_last_saved_unix = timestamp
	_autosave_elapsed = 0.0
	has_unsaved_changes = false if slot == active_slot else has_unsaved_changes
	save_completed.emit(slot, timestamp)
	return {"ok": true, "slot": slot, "saved_at_unix": timestamp, "version": SAVE_VERSION}


func load_slot(slot: int) -> Dictionary:
	if not _is_valid_slot(slot):
		return {
			"ok": false,
			"missing": false,
			"error": "Save slot must be between 1 and %d." % MAX_SAVE_SLOTS
		}
	var main_path: String = _slot_path(slot)
	var main_result: Dictionary = _read_candidate(main_path)
	if bool(main_result.get("ok", false)):
		main_result["recovered_from_backup"] = false
		return main_result
	var backup_path: String = _backup_path(slot)
	var backup_result: Dictionary = _read_candidate(backup_path)
	if bool(backup_result.get("ok", false)):
		var reason: String = str(main_result.get("error", "Primary save is missing."))
		backup_result["recovered_from_backup"] = true
		backup_result["recovery_reason"] = reason
		save_recovered.emit(slot, backup_path, reason)
		return backup_result
	return {
		"ok": false,
		"missing":
		bool(main_result.get("missing", false)) and bool(backup_result.get("missing", false)),
		"error": str(main_result.get("error", "Save could not be read.")),
		"backup_error": str(backup_result.get("error", "Backup could not be read.")),
	}


func list_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot in range(1, MAX_SAVE_SLOTS + 1):
		var result: Dictionary = load_slot(slot)
		(
			slots
			. append(
				{
					"slot": slot,
					"exists": not bool(result.get("missing", false)),
					"valid": bool(result.get("ok", false)),
					"saved_at_unix": int(result.get("saved_at_unix", 0)),
					"recovered_from_backup": bool(result.get("recovered_from_backup", false)),
					"error": str(result.get("error", "")),
				}
			)
		)
	return slots


func get_last_saved_unix() -> int:
	return _last_saved_unix


func _read_candidate(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "missing": true, "error": "File does not exist."}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {
			"ok": false,
			"missing": false,
			"error": "Could not open save file: %s" % error_string(FileAccess.get_open_error())
		}
	var raw_text: String = file.get_as_text()
	file.close()
	var parser := JSON.new()
	var parse_error: Error = parser.parse(raw_text)
	if parse_error != OK:
		return {
			"ok": false, "missing": false, "error": "Invalid JSON: %s" % parser.get_error_message()
		}
	if not parser.data is Dictionary:
		return {"ok": false, "missing": false, "error": "Save envelope is not an object."}
	var envelope: Dictionary = parser.data
	var payload: Variant = envelope.get("payload")
	if not payload is Dictionary:
		return {"ok": false, "missing": false, "error": "Save payload is missing or invalid."}
	var expected_checksum: String = str(envelope.get("sha256", ""))
	var payload_json: String = _extract_top_level_field_json(raw_text, "payload")
	var actual_checksum: String = _checksum_json_text(_compact_json(payload_json))
	if (
		expected_checksum.is_empty()
		or payload_json.is_empty()
		or expected_checksum != actual_checksum
	):
		return {"ok": false, "missing": false, "error": "Save checksum does not match."}
	var version: int = int(payload.get("version", -1))
	if version < 0 or version > SAVE_VERSION:
		return {"ok": false, "missing": false, "error": "Unsupported save version %d." % version}
	var data: Variant = payload.get("data", {})
	if not data is Dictionary:
		return {"ok": false, "missing": false, "error": "Save data is not an object."}
	var migration_result: Dictionary = _migrate_data(version, data)
	if not bool(migration_result.get("ok", false)):
		return {
			"ok": false,
			"missing": false,
			"error": str(migration_result.get("error", "Save migration failed."))
		}
	return {
		"ok": true,
		"missing": false,
		"data": migration_result["data"],
		"version": SAVE_VERSION,
		"source_version": version,
		"saved_at_unix": int(payload.get("saved_at_unix", 0)),
		"needs_migration": version != SAVE_VERSION,
	}


func _migrate_data(version: int, original_data: Dictionary) -> Dictionary:
	var migrated: Dictionary = original_data.duplicate(true)
	var current_version: int = version
	while current_version < SAVE_VERSION:
		match current_version:
			0:
				# Version 0 stored the player's location at the top level.
				if migrated.has("player_position") and not migrated.has("player"):
					migrated["player"] = {"position": migrated["player_position"]}
				migrated.erase("player_position")
				current_version = 1
			_:
				return {
					"ok": false,
					"error": "No migration is registered for save version %d." % current_version
				}
	return {"ok": true, "data": migrated}


func _checksum(payload: Dictionary) -> String:
	return _checksum_json_text(JSON.stringify(payload, "", true, true))


func _checksum_json_text(payload_json: String) -> String:
	if payload_json.is_empty():
		return ""
	var context := HashingContext.new()
	var start_error: Error = context.start(HashingContext.HASH_SHA256)
	if start_error != OK:
		return ""
	var update_error: Error = context.update(payload_json.to_utf8_buffer())
	if update_error != OK:
		return ""
	return context.finish().hex_encode()


func _extract_top_level_field_json(source: String, field_name: String) -> String:
	var cursor: int = _skip_json_whitespace(source, 0)
	if cursor >= source.length() or source.substr(cursor, 1) != "{":
		return ""
	cursor += 1
	# Dictionary parsing keeps only one duplicate key; reject ambiguity before checksum verification.
	var seen_keys: Dictionary = {}
	var extracted_value: String = ""
	while cursor < source.length():
		cursor = _skip_json_whitespace(source, cursor)
		if cursor >= source.length() or source.substr(cursor, 1) == "}":
			return ""
		if source.substr(cursor, 1) != '"':
			return ""
		var key_start: int = cursor
		var key_end: int = _json_string_end(source, key_start)
		if key_end < 0:
			return ""
		var parsed_key: Variant = JSON.parse_string(
			source.substr(key_start, key_end - key_start + 1)
		)
		if typeof(parsed_key) != TYPE_STRING or seen_keys.has(parsed_key):
			return ""
		seen_keys[parsed_key] = true
		cursor = _skip_json_whitespace(source, key_end + 1)
		if cursor >= source.length() or source.substr(cursor, 1) != ":":
			return ""
		cursor = _skip_json_whitespace(source, cursor + 1)
		var value_start: int = cursor
		var value_end: int = _json_value_end(source, value_start)
		if value_end < 0:
			return ""
		if parsed_key == field_name:
			extracted_value = source.substr(value_start, value_end - value_start)
		cursor = _skip_json_whitespace(source, value_end)
		if cursor >= source.length():
			return ""
		var separator: String = source.substr(cursor, 1)
		if separator == ",":
			cursor += 1
			continue
		if separator == "}":
			return extracted_value
		return ""
	return ""


func _json_string_end(source: String, start: int) -> int:
	var escaped: bool = false
	for index in range(start + 1, source.length()):
		var character: String = source.substr(index, 1)
		if escaped:
			escaped = false
		elif character == "\\":
			escaped = true
		elif character == '"':
			return index
	return -1


func _json_value_end(source: String, start: int) -> int:
	if start >= source.length():
		return -1
	var first_character: String = source.substr(start, 1)
	if first_character == '"':
		var string_end: int = _json_string_end(source, start)
		return string_end + 1 if string_end >= 0 else -1
	if first_character == "{" or first_character == "[":
		var depth: int = 0
		var in_string: bool = false
		var escaped: bool = false
		for index in range(start, source.length()):
			var character: String = source.substr(index, 1)
			if in_string:
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == '"':
					in_string = false
			elif character == '"':
				in_string = true
			elif character == "{" or character == "[":
				depth += 1
			elif character == "}" or character == "]":
				depth -= 1
				if depth == 0:
					return index + 1
		return -1
	var cursor: int = start
	while cursor < source.length():
		var character: String = source.substr(cursor, 1)
		if character in [",", "}", "]", " ", "\t", "\n", "\r"]:
			break
		cursor += 1
	return cursor if cursor > start else -1


func _skip_json_whitespace(source: String, start: int) -> int:
	var cursor: int = start
	while cursor < source.length() and source.substr(cursor, 1) in [" ", "\t", "\n", "\r"]:
		cursor += 1
	return cursor


func _compact_json(source: String) -> String:
	var compact: String = ""
	var in_string: bool = false
	var escaped: bool = false
	for character: String in source:
		if in_string:
			compact += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == '"':
				in_string = false
		elif character == '"':
			in_string = true
			compact += character
		elif character not in [" ", "\t", "\n", "\r"]:
			compact += character
	return compact


func _replace_with_backup(main_path: String, temp_path: String, backup_path: String) -> Error:
	var absolute_main: String = ProjectSettings.globalize_path(main_path)
	var absolute_temp: String = ProjectSettings.globalize_path(temp_path)
	var absolute_backup: String = ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(backup_path):
		var remove_error: Error = DirAccess.remove_absolute(absolute_backup)
		if remove_error != OK:
			return remove_error
	if FileAccess.file_exists(main_path):
		var backup_error: Error = DirAccess.rename_absolute(absolute_main, absolute_backup)
		if backup_error != OK:
			return backup_error
	var replace_error: Error = DirAccess.rename_absolute(absolute_temp, absolute_main)
	if replace_error != OK:
		if FileAccess.file_exists(backup_path) and not FileAccess.file_exists(main_path):
			DirAccess.rename_absolute(absolute_backup, absolute_main)
		return replace_error
	return OK


func _remove_file_if_present(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _slot_path(slot: int) -> String:
	return storage_root.path_join("slot_%02d.json" % slot)


func _backup_path(slot: int) -> String:
	return _slot_path(slot) + ".bak"


func _is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= MAX_SAVE_SLOTS


func _is_json_value(value: Variant, depth: int) -> bool:
	if depth > MAX_JSON_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for item in value:
				if not _is_json_value(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) != TYPE_STRING or not _is_json_value(value[key], depth + 1):
					return false
			return true
		_:
			return false


func _save_error(slot: int, message: String) -> Dictionary:
	save_failed.emit(slot, message)
	return {"ok": false, "slot": slot, "error": message}
