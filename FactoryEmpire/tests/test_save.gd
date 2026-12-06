extends TestCase

const DIR := "user://test_saves/"


func _fresh() -> SaveManager:
	DirAccess.make_dir_recursive_absolute(DIR)
	var m := SaveManager.new(DIR)
	m.delete_all()
	var d := DirAccess.open(DIR)
	for f in d.get_files():
		d.remove(f)
	return m


func _sample() -> Dictionary:
	var s := new_sim()
	s.cash = 1234.5
	s.automate_station(1)
	return {"factory": s.to_dict(), "quests": {"main_index": 3, "completed": ["a", "b", "c"]}, "settings": {"lang": "tr"}, "meta": {}}


func test_encode_decode_roundtrip() -> void:
	var data := _sample()
	var r := SaveManager.decode(SaveManager.encode(data, 1000.0))
	check(r["ok"], "decoded")
	check_near(float(r["data"]["factory"]["cash"]), 1234.5 - 12.0, 0.0001, "cash preserved")
	check_eq(int(r["data"]["quests"]["main_index"]), 3)
	check_near(float(r["saved_at"]), 1000.0, 0.001)


func test_write_and_read() -> void:
	var m := _fresh()
	check(m.write(_sample(), 5000.0), "write ok")
	var r := m.read()
	check(r["ok"], "read ok")
	check_eq(r["source"], "main")
	check(not FileAccess.file_exists(m.tmp_path()), "tmp file renamed away")
	check(m.write(_sample(), 6000.0), "second write")
	check(FileAccess.file_exists(m.backup_path()), "backup rotated")


func test_checksum_detects_tampering() -> void:
	var text := SaveManager.encode(_sample(), 1.0)
	var tampered := text.replace("1222.5", "9999999")
	check(tampered != text, "tamper applied")
	var r := SaveManager.decode(tampered)
	check(not r["ok"], "tamper rejected")
	check_eq(r["error"], "checksum")


func test_corrupt_main_recovers_from_backup() -> void:
	var m := _fresh()
	m.write(_sample(), 1.0)
	var second := _sample()
	second["factory"]["cash"] = 777.0
	m.write(second, 2.0)
	# corrupt main save (simulated truncated write)
	var f := FileAccess.open(m.main_path(), FileAccess.WRITE)
	f.store_string("{\"format\":\"factory_empire_save\",\"payl")
	f.close()
	var r := m.read()
	check(r["ok"], "recovered")
	check_eq(r["source"], "backup")
	check(r["recovered"], "flagged as recovered")
	check_near(float(r["data"]["factory"]["cash"]), 1222.5, 0.001, "backup = previous good save")
	var kept := DirAccess.open(DIR).get_files()
	var has_corrupt := false
	for n in kept:
		if n.begins_with("save.corrupt"):
			has_corrupt = true
	check(has_corrupt, "corrupt file preserved, not deleted")


func test_both_corrupt_reports_without_crash() -> void:
	var m := _fresh()
	for p in [m.main_path(), m.backup_path()]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string("garbage")
		f.close()
	var r := m.read()
	check(not r["ok"])
	check_eq(r["error"], "no_valid_save")


func test_migration_from_v1() -> void:
	var v1_data := {"factory": _sample()["factory"], "quest_index": 4}
	var payload := JSON.stringify(v1_data)
	var env := {"format": "factory_empire_save", "version": 1, "saved_at": 10.0, "checksum": payload.sha256_text(), "payload": payload}
	var r := SaveManager.decode(JSON.stringify(env))
	check(r["ok"], "v1 decoded")
	check_eq(int(r["data"]["quests"]["main_index"]), 4, "quest index migrated")
	check(r["data"].has("settings"), "settings added")
	check(not r["data"].has("quest_index"), "old key removed")
	check_eq(int(r["data"]["save_version"]), SaveManager.CURRENT_VERSION)


func test_newer_version_not_loaded_but_not_deleted() -> void:
	var payload := JSON.stringify({"x": 1})
	var env := {"format": "factory_empire_save", "version": 999, "saved_at": 1.0, "checksum": payload.sha256_text(), "payload": payload}
	var r := SaveManager.decode(JSON.stringify(env))
	check(not r["ok"])
	check_eq(r["error"], "newer_version")


func test_leftover_tmp_does_not_break_load() -> void:
	var m := _fresh()
	m.write(_sample(), 1.0)
	var f := FileAccess.open(m.tmp_path(), FileAccess.WRITE)
	f.store_string("partial")
	f.close()
	check(m.read()["ok"], "main still loads")
	check(m.write(_sample(), 2.0), "write over stale tmp")
