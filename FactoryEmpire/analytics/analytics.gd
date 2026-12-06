extends Node
## Analytics Engine (local backend).
##
## V0.1 has no remote analytics SDK: events are kept in memory and, in debug
## builds, appended to user://analytics_dev.jsonl for inspection. No personal
## data is recorded (no device ids, no names) - only gameplay event names,
## small numeric parameters and session-relative time. A Firebase backend can
## be plugged in later behind the same log_event() API once consent (UMP) is
## implemented.

const DEV_LOG := "user://analytics_dev.jsonl"
const MAX_MEMORY := 500

var enabled := true
var recent: Array = []
var _session_start_ms := 0


func _ready() -> void:
	_session_start_ms = Time.get_ticks_msec()


func log_event(name: String, params: Dictionary = {}) -> void:
	if not enabled:
		return
	var e := {"e": name, "t": (Time.get_ticks_msec() - _session_start_ms) / 1000.0, "p": params}
	recent.append(e)
	if recent.size() > MAX_MEMORY:
		recent.pop_front()
	if OS.is_debug_build() and not Engine.is_editor_hint():
		var f := FileAccess.open(DEV_LOG, FileAccess.READ_WRITE if FileAccess.file_exists(DEV_LOG) else FileAccess.WRITE)
		if f:
			if f.get_length() > 512 * 1024:
				f.close()
				f = FileAccess.open(DEV_LOG, FileAccess.WRITE)
			f.seek_end()
			f.store_line(JSON.stringify(e))
			f.close()


func count(name: String) -> int:
	var n := 0
	for e in recent:
		if e["e"] == name:
			n += 1
	return n
