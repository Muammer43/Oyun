class_name SaveManager
extends RefCounted
## Save Engine.
##
## File layout (all under user://):
##   save.json      current save
##   save.bak       previous good save (rotated on every successful write)
##   save.tmp       write-in-progress file (atomic write)
##   save.corrupt.* unreadable saves are kept, never silently deleted
##
## Envelope: {"format", "version", "saved_at", "checksum", "payload"} where
## payload is the JSON text of the game data and checksum its SHA-256. The
## checksum detects corruption (truncated writes, bit rot); it is NOT an
## anti-cheat measure - purchase entitlements must never rely on it.

const FORMAT := "factory_empire_save"
const CURRENT_VERSION := 2

var dir_path: String = "user://"
var main_name: String = "save.json"


func _init(directory: String = "user://") -> void:
	dir_path = directory
	if not dir_path.ends_with("/"):
		dir_path += "/"


func main_path() -> String:
	return dir_path + main_name


func backup_path() -> String:
	return dir_path + "save.bak"


func tmp_path() -> String:
	return dir_path + "save.tmp"


static func encode(data: Dictionary, now_unix: float) -> String:
	var payload := JSON.stringify(data)
	var env := {
		"format": FORMAT,
		"version": CURRENT_VERSION,
		"saved_at": now_unix,
		"checksum": payload.sha256_text(),
		"payload": payload,
	}
	return JSON.stringify(env)


## Returns {"ok": bool, "data": Dictionary, "version": int, "saved_at": float, "error": String}
static func decode(text: String) -> Dictionary:
	var res := {"ok": false, "data": {}, "version": 0, "saved_at": 0.0, "error": ""}
	if text.strip_edges().is_empty():
		res["error"] = "empty"
		return res
	var env = JSON.parse_string(text)
	if typeof(env) != TYPE_DICTIONARY:
		res["error"] = "not_json"
		return res
	if String(env.get("format", "")) != FORMAT:
		res["error"] = "bad_format"
		return res
	var payload := String(env.get("payload", ""))
	if payload.sha256_text() != String(env.get("checksum", "")):
		res["error"] = "checksum"
		return res
	var data = JSON.parse_string(payload)
	if typeof(data) != TYPE_DICTIONARY:
		res["error"] = "bad_payload"
		return res
	var version := int(env.get("version", 0))
	if version > CURRENT_VERSION:
		res["error"] = "newer_version"
		return res
	res["data"] = migrate(data, version)
	res["version"] = version
	res["saved_at"] = float(env.get("saved_at", 0.0))
	res["ok"] = true
	return res


## Upgrades older save data step by step to CURRENT_VERSION.
static func migrate(data: Dictionary, from_version: int) -> Dictionary:
	var d := data.duplicate(true)
	var v := from_version
	while v < CURRENT_VERSION:
		match v:
			0, 1:
				# v1 (pre-release) stored the main quest index flat and had no
				# settings block.
				if d.has("quest_index") and not d.has("quests"):
					d["quests"] = {"main_index": int(d["quest_index"]), "claimable": false}
					d.erase("quest_index")
				if not d.has("settings"):
					d["settings"] = {}
				v = 2
			_:
				v += 1
	d["save_version"] = CURRENT_VERSION
	return d


## Atomic write: tmp file -> verify -> rotate backup -> rename into place.
func write(data: Dictionary, now_unix: float) -> bool:
	var text := encode(data, now_unix)
	var f := FileAccess.open(tmp_path(), FileAccess.WRITE)
	if f == null:
		push_warning("save: cannot open tmp: %s" % FileAccess.get_open_error())
		return false
	f.store_string(text)
	f.flush()
	f.close()
	# verify what actually reached the disk
	var check := FileAccess.get_file_as_string(tmp_path())
	if not decode(check)["ok"]:
		push_warning("save: verification of tmp failed")
		return false
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return false
	if FileAccess.file_exists(main_path()):
		# keep the last good save as backup
		if decode(FileAccess.get_file_as_string(main_path()))["ok"]:
			dir.copy(main_path(), backup_path())
	var err := dir.rename(tmp_path(), main_path())
	if err != OK:
		dir.remove(main_path())
		err = dir.rename(tmp_path(), main_path())
	return err == OK


## Loads main save, falling back to the backup. Corrupt files are preserved.
## Returns decode() result plus "source": "main" | "backup" | "none" and
## "recovered": bool.
func read() -> Dictionary:
	var main_exists := FileAccess.file_exists(main_path())
	if main_exists:
		var r := decode(FileAccess.get_file_as_string(main_path()))
		if r["ok"]:
			r["source"] = "main"
			r["recovered"] = false
			return r
		_quarantine(main_path(), String(r["error"]))
	if FileAccess.file_exists(backup_path()):
		var b := decode(FileAccess.get_file_as_string(backup_path()))
		if b["ok"]:
			b["source"] = "backup"
			b["recovered"] = main_exists
			return b
	return {"ok": false, "data": {}, "source": "none", "recovered": false, "error": "no_valid_save" if main_exists else "no_save", "version": 0, "saved_at": 0.0}


func _quarantine(path: String, reason: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	var target := dir_path + "save.corrupt.%d.%s" % [int(Time.get_unix_time_from_system()), reason]
	dir.copy(path, target)
	push_warning("save: corrupt save kept as %s" % target)


func delete_all() -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for p in [main_path(), backup_path(), tmp_path()]:
		if FileAccess.file_exists(p):
			dir.remove(p)
