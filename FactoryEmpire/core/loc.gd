extends Node
## Lightweight JSON localization. Missing keys fall back to English, then to
## the key itself, so a partially translated language never breaks the UI.
## Add a language by dropping localization/<code>.json and listing it here.

signal language_changed

const SUPPORTED := ["tr", "en"]
const PLANNED := ["de", "es", "pt", "fr", "ja"]

var lang: String = "en"
var _tables: Dictionary = {}


func _init() -> void:
	for code in SUPPORTED:
		var path := "res://localization/%s.json" % code
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(d) == TYPE_DICTIONARY:
				_tables[code] = d
	var sys := OS.get_locale_language()
	lang = sys if _tables.has(sys) else "en"


func set_language(code: String) -> void:
	if _tables.has(code) and code != lang:
		lang = code
		language_changed.emit()


func has_key(key: String) -> bool:
	return _tables.get(lang, {}).has(key) or _tables.get("en", {}).has(key)


func t(key: String, args: Array = []) -> String:
	var s = _tables.get(lang, {}).get(key, null)
	if s == null:
		s = _tables.get("en", {}).get(key, key)
	var out := String(s)
	if not args.is_empty():
		out = out.format(args)
	return out
