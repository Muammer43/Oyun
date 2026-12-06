class_name EconomyRules
extends RefCounted
## Pure balance formulas. Every number comes from config/economy.json or a
## factory definition, so balancing never requires code changes.


## Production multiplier of a station level: linear growth per level, plus a
## multiplicative jump at every milestone level (10, 25, 50, 75, 100).
## Production growth and cost growth are controlled by separate parameters.
static func rate_mult(level: int, econ: Dictionary) -> float:
	var m: float = 1.0 + float(econ.get("rate_per_level", 0.2)) * float(level - 1)
	for ms in econ.get("milestones", []):
		if level >= int(ms):
			m *= float(econ.get("milestone_mult", 2.0))
	return m


## Geometric upgrade cost to go from `level` to `level + 1`.
static func upgrade_cost(sdef: Dictionary, level: int) -> float:
	return float(sdef.get("upgrade_base", 10.0)) * pow(float(sdef.get("upgrade_growth", 1.15)), float(level - 1))


## Total cost of buying `count` consecutive upgrades starting from `level`.
static func upgrade_cost_bulk(sdef: Dictionary, level: int, count: int) -> float:
	var total := 0.0
	for k in count:
		total += upgrade_cost(sdef, level + k)
	return total


static func energy_kw(sdef: Dictionary, level: int, econ: Dictionary) -> float:
	return float(sdef.get("energy_kw", 0.0)) * (1.0 + float(econ.get("energy_per_level", 0.08)) * float(level - 1))


static func warehouse_capacity(category: String, level: int, econ: Dictionary) -> float:
	var w: Dictionary = econ["warehouse"][category]
	return floor(float(w["base_cap"]) * pow(float(w["cap_growth"]), float(level - 1)))


static func warehouse_cost(category: String, level: int, econ: Dictionary) -> float:
	var w: Dictionary = econ["warehouse"][category]
	return float(w["base_cost"]) * pow(float(w["cost_growth"]), float(level - 1))


static func grid_capacity(level: int, econ: Dictionary) -> float:
	var g: Dictionary = econ["grid"]
	return float(g["base_kw"]) * pow(float(g["kw_growth"]), float(level - 1))


static func grid_cost(level: int, econ: Dictionary) -> float:
	var g: Dictionary = econ["grid"]
	return float(g["base_cost"]) * pow(float(g["cost_growth"]), float(level - 1))


## Visual / naming tier index (0..5) for a machine level.
static func tier_index(level: int, econ: Dictionary) -> int:
	var idx := 0
	var tiers: Array = econ.get("tiers", [])
	for i in tiers.size():
		if level >= int(tiers[i]["min"]):
			idx = i
	return idx


static func tier_key(level: int, econ: Dictionary) -> String:
	var tiers: Array = econ.get("tiers", [])
	if tiers.is_empty():
		return ""
	return String(tiers[tier_index(level, econ)]["key"])
