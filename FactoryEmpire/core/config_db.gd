extends Node
## Loads all data-driven definitions (economy, factories, quests).
## Adding a factory = adding a JSON file; the engine needs no change.

const FACTORY_DIR := "res://config/factories/"
const FACTORY_ORDER := ["wood_workshop", "metal_works", "food_plant"]

var economy: Dictionary = {}
var factories: Dictionary = {}
var quests: Dictionary = {}


func _init() -> void:
	reload()


func reload() -> void:
	economy = load_json("res://config/economy.json")
	quests = load_json("res://config/quests.json")
	factories.clear()
	for id in FACTORY_ORDER:
		var d := load_json(FACTORY_DIR + id + ".json")
		if not d.is_empty():
			factories[id] = d


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("config missing: " + path)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("config invalid JSON: " + path)
		return {}
	return parsed


func factory(id: String) -> Dictionary:
	return factories.get(id, {})
