extends TestCase


func _cfg() -> Dictionary:
	return _json("res://config/quests.json")


func test_tutorial_flow_is_completable_by_play() -> void:
	var s := new_sim()
	var q := QuestTracker.new()
	q.setup(_cfg())
	check_eq(q.current()["id"], "q_first_planks")
	check_eq(q.target_station(s), 1, "tutorial points at saw")
	check(not q.can_claim(s))
	# play: tap saw several times
	for k in 6:
		s.tap_station(1)
		run(s, 2.5)
	check(q.can_claim(s), "10 planks produced by tapping: %f" % float(s.stats["produced"]["plank"]))
	var cash0 := s.cash
	check_near(q.claim(s), 10.0, 0.0001, "reward")
	check_near(s.cash, cash0 + 10.0, 0.0001, "reward credited")
	check_eq(q.current()["id"], "q_first_sale")
	for k in 6:
		s.tap_station(s.dock_index())
		run(s, 2.5)
	check(q.can_claim(s), "sold 10")


func test_reward_only_once() -> void:
	var s := new_sim()
	var q := QuestTracker.new()
	q.setup(_cfg())
	s.stats["produced"]["plank"] = 100.0
	var c0 := s.cash
	q.claim(s)
	var c1 := s.cash
	check_near(c1 - c0, 10.0, 0.0001)
	# next quest is not complete -> claim refused
	check_near(q.claim(s), -1.0, 0.0001)
	check_near(s.cash, c1, 0.0001, "no double reward")
	# restoring an old index after claiming does not pay again
	q.from_dict({"main_index": 0, "completed": ["q_first_planks"]})
	check_near(q.claim(s), -1.0, 0.0001, "already-claimed id not paid again")


func test_all_quest_types_valid() -> void:
	var s := new_sim()
	var q := QuestTracker.new()
	q.setup(_cfg())
	for quest in q.quests:
		var p := q.progress(quest, s)
		check(float(p[1]) > 0.0, "goal > 0 for %s" % quest["id"])
		if quest.has("station"):
			check(q._station_index(s, quest["station"]) >= 0, "station exists for %s" % quest["id"])
