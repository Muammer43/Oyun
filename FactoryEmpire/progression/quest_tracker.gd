class_name QuestTracker
extends RefCounted
## Main progression quests. The first quests double as the interactive
## tutorial (they point at a station). Progress is read from the real
## simulation state; rewards are cash and are only granted once.

var quests: Array = []
var main_index: int = 0
var completed: Array = []   # ids claimed


func setup(quest_cfg: Dictionary) -> void:
	quests = quest_cfg.get("main", [])
	main_index = 0
	completed.clear()


func current() -> Dictionary:
	if main_index < 0 or main_index >= quests.size():
		return {}
	return quests[main_index]


func all_done() -> bool:
	return main_index >= quests.size()


func _station_index(sim: FactorySim, id: String) -> int:
	for i in sim.station_count():
		if String(sim.sdef(i)["id"]) == id:
			return i
	return -1


## Returns [progress, goal] for a quest against the given simulation.
func progress(q: Dictionary, sim: FactorySim) -> Array:
	match String(q.get("type", "")):
		"produce":
			return [float(sim.stats["produced"].get(String(q["resource"]), 0.0)), float(q["count"])]
		"sell":
			return [float(sim.stats["sold_units"]), float(q["count"])]
		"automate":
			var i := _station_index(sim, String(q["station"]))
			return [1.0 if i >= 0 and sim.stations[i]["automated"] else 0.0, 1.0]
		"unlock":
			var j := _station_index(sim, String(q["station"]))
			return [1.0 if j >= 0 and sim.stations[j]["unlocked"] else 0.0, 1.0]
		"station_level":
			var k := _station_index(sim, String(q["station"]))
			return [float(sim.stations[k]["level"]) if k >= 0 else 0.0, float(q["level"])]
		"earn_total":
			return [float(sim.stats["earned_total"]), float(q["amount"])]
		"warehouse_level":
			return [float(sim.warehouse_levels[String(q["category"])]), float(q["level"])]
		"grid_level":
			return [float(sim.grid_level), float(q["level"])]
		"resolve_bottleneck":
			return [float(sim.stats["bottlenecks_resolved"]), float(q["count"])]
	return [0.0, 1.0]


func is_complete(q: Dictionary, sim: FactorySim) -> bool:
	if q.is_empty():
		return false
	var p := progress(q, sim)
	return float(p[0]) >= float(p[1])


func can_claim(sim: FactorySim) -> bool:
	return is_complete(current(), sim)


## Grants the reward exactly once and advances. Returns reward or -1.
func claim(sim: FactorySim) -> float:
	var q := current()
	if q.is_empty() or not is_complete(q, sim):
		return -1.0
	if completed.has(q["id"]):
		main_index += 1
		return -1.0
	var reward := float(q.get("reward", 0.0))
	sim.cash += reward
	completed.append(q["id"])
	main_index += 1
	return reward


## Index of the station the current quest is about (tutorial highlight).
func target_station(sim: FactorySim) -> int:
	var q := current()
	if q.is_empty() or not q.has("station"):
		return -1
	return _station_index(sim, String(q["station"]))


func to_dict() -> Dictionary:
	return {"main_index": main_index, "completed": completed.duplicate()}


func from_dict(d: Dictionary) -> void:
	main_index = clampi(int(d.get("main_index", 0)), 0, quests.size())
	completed = []
	for c in d.get("completed", []):
		completed.append(String(c))
