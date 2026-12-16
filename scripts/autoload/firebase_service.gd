extends Node

signal table_joined(table_data: Dictionary)
signal table_updated(table_data: Dictionary)
signal game_log_saved(doc_id: String)
signal request_failed(context: String, message: String)

const PROJECT_ID := "royal-rummy-app-2026"
const BASE_URL := "https://firestore.googleapis.com/v1/projects/royal-rummy-app-2026/databases/(default)/documents"

func _make_http() -> HTTPRequest:
	var http := HTTPRequest.new()
	add_child(http)
	return http

func _headers() -> PackedStringArray:
	return PackedStringArray(["Content-Type: application/json"])

# ==============================================================================
# AUTO-MATCHMAKING: FIND OR CREATE TABLE BY PLAYER COUNT
# ==============================================================================
func find_or_create_table(mode: String, max_players: int, player_name: String) -> void:
	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			request_failed.emit("find_or_create_table", "HTTP %d" % code)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			_create_table(mode, max_players, player_name)
			return
		var docs: Array = parsed.get("documents", [])
		for doc in docs:
			var t := _from_fs_doc(doc)
			if t.get("status", "") == "waiting" and t.get("mode", "") == mode and int(t.get("max_players", 0)) == max_players:
				var plist: Array = t.get("players", [])
				if plist.size() < max_players:
					if not plist.has(player_name):
						plist.append(player_name)
					_join_existing_table(t["id"], plist, mode, max_players)
					return
		_create_table(mode, max_players, player_name)
	)
	http.request("%s/tables?pageSize=25" % BASE_URL, _headers(), HTTPClient.METHOD_GET)

func _create_table(mode: String, max_players: int, player_name: String) -> void:
	var table_id := "RR-%04d" % (1000 + (randi() % 9000))
	var payload := {
		"fields": {
			"mode": {"stringValue": mode},
			"max_players": {"integerValue": str(max_players)},
			"status": {"stringValue": "waiting"},
			"players": {"arrayValue": {"values": [{"stringValue": player_name}]}},
			"created_at": {"integerValue": str(int(Time.get_unix_time_from_system()))}
		}
	}
	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			request_failed.emit("create_table", "HTTP %d" % code)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			table_joined.emit(_from_fs_doc(parsed))
	)
	http.request("%s/tables?documentId=%s" % [BASE_URL, table_id], _headers(), HTTPClient.METHOD_POST, JSON.stringify(payload))

func _join_existing_table(table_id: String, players: Array, mode: String, max_players: int) -> void:
	var arr_vals: Array = []
	for p in players:
		arr_vals.append({"stringValue": str(p)})
	var status_val := "playing" if players.size() >= max_players else "waiting"
	var payload := {
		"fields": {
			"players": {"arrayValue": {"values": arr_vals}},
			"status": {"stringValue": status_val},
			"mode": {"stringValue": mode},
			"max_players": {"integerValue": str(max_players)}
		}
	}
	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			request_failed.emit("join_table", "HTTP %d" % code)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			table_joined.emit(_from_fs_doc(parsed))
	)
	var url := "%s/tables/%s?updateMask.fieldPaths=players&updateMask.fieldPaths=status" % [BASE_URL, table_id]
	http.request(url, _headers(), HTTPClient.METHOD_PATCH, JSON.stringify(payload))

func poll_table(table_id: String) -> void:
	if table_id.is_empty():
		return
	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			table_updated.emit(_from_fs_doc(parsed))
	)
	http.request("%s/tables/%s" % [BASE_URL, table_id], _headers(), HTTPClient.METHOD_GET)

func mark_table_playing(table_id: String) -> void:
	if table_id.is_empty():
		return
	var payload := {"fields": {"status": {"stringValue": "playing"}}}
	var http := _make_http()
	http.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray):
		http.queue_free()
	)
	http.request("%s/tables/%s?updateMask.fieldPaths=status" % [BASE_URL, table_id], _headers(), HTTPClient.METHOD_PATCH, JSON.stringify(payload))

func leave_table(table_id: String, player_name: String) -> void:
	if table_id.is_empty():
		return
	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			return
		var t := _from_fs_doc(parsed)
		var plist: Array = t.get("players", [])
		plist.erase(player_name)
		var arr_vals: Array = []
		for p in plist:
			arr_vals.append({"stringValue": str(p)})
		var new_status := "closed" if plist.is_empty() else str(t.get("status", "waiting"))
		var patch := {
			"fields": {
				"players": {"arrayValue": {"values": arr_vals}},
				"status": {"stringValue": new_status}
			}
		}
		var h2 := _make_http()
		h2.request_completed.connect(func(_r2: int, _c2: int, _h2: PackedStringArray, _b2: PackedByteArray): h2.queue_free())
		h2.request("%s/tables/%s?updateMask.fieldPaths=players&updateMask.fieldPaths=status" % [BASE_URL, table_id], _headers(), HTTPClient.METHOD_PATCH, JSON.stringify(patch))
	)
	http.request("%s/tables/%s" % [BASE_URL, table_id], _headers(), HTTPClient.METHOD_GET)

# ==============================================================================
# GAME LOG STORAGE TO FIRESTORE
# ==============================================================================
func save_game_log(log_data: Dictionary) -> void:
	var player_vals: Array = []
	for p in log_data.get("players", []):
		player_vals.append({
			"mapValue": {
				"fields": {
					"name": {"stringValue": str(p.get("name", ""))},
					"rank": {"integerValue": str(int(p.get("rank", 1)))},
					"status": {"stringValue": str(p.get("status", ""))},
					"deadwood": {"integerValue": str(int(p.get("deadwood", 0)))},
					"chip_delta": {"integerValue": str(int(p.get("chip_delta", 0)))}
				}
			}
		})

	var payload := {
		"fields": {
			"table_id": {"stringValue": str(log_data.get("table_id", "SOLO"))},
			"mode": {"stringValue": str(log_data.get("mode", "indian"))},
			"round": {"integerValue": str(int(log_data.get("round", 1)))},
			"winner": {"stringValue": str(log_data.get("winner", ""))},
			"timestamp": {"integerValue": str(int(Time.get_unix_time_from_system()))},
			"players": {"arrayValue": {"values": player_vals}}
		}
	}

	var http := _make_http()
	http.request_completed.connect(func(result: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 400:
			request_failed.emit("save_game_log", "HTTP %d" % code)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			var full_name: String = parsed.get("name", "")
			var doc_id := full_name.get_file()
			game_log_saved.emit(doc_id)
	)
	http.request("%s/game_logs" % BASE_URL, _headers(), HTTPClient.METHOD_POST, JSON.stringify(payload))

func _from_fs_doc(doc: Dictionary) -> Dictionary:
	var full_name: String = doc.get("name", "")
	var fields: Dictionary = doc.get("fields", {})
	var out := {"id": full_name.get_file()}
	for k in fields:
		var v: Dictionary = fields[k]
		if v.has("stringValue"):
			out[k] = v["stringValue"]
		elif v.has("integerValue"):
			out[k] = int(v["integerValue"])
		elif v.has("arrayValue"):
			var arr: Array = []
			for item in v["arrayValue"].get("values", []):
				if item.has("stringValue"):
					arr.append(item["stringValue"])
			out[k] = arr
	return out
