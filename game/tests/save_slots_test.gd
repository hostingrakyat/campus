extends Node
## Save slots (Play review asked for "save-savean"): migration of the old single save, three independent slots,
## the slot picker popup. Run: godot --headless --path game res://tests/save_slots_test.tscn
## The player's own saves and meta.json are backed up first and restored afterwards.

var failures: Array[String] = []
var _files := {}


class FakeMain:
	extends Node
	var calls: Array[String] = []

	func close_top_modal() -> void:
		calls.append("close")

	func goto(name: String, _args: Dictionary = {}) -> void:
		calls.append("goto:" + name)

	func resume() -> void:
		calls.append("resume")

	func open_modal(_c: Control, _d: bool = true) -> Control:
		calls.append("modal")
		return _c


func _ready() -> void:
	_backup()
	check_migration()
	check_slots_are_independent()
	check_free_slot_and_delete()
	await check_popup()
	_restore()
	print("SAVE SLOTS TEST: ", "PASS" if failures.is_empty() else "FAIL")
	for f: String in failures:
		print("FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)


func _paths() -> Array[String]:
	var p: Array[String] = [Game.LEGACY_PATH, Meta.PATH]
	for i in range(1, Game.SLOT_COUNT + 1):
		p.append(Game.slot_path(i))
	return p


func _backup() -> void:
	for p in _paths():
		_files[p] = FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else null


func _restore() -> void:
	for p: String in _files:
		if _files[p] == null:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		else:
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_string(_files[p])
			f.close()
	Meta.load_meta()


func _wipe() -> void:
	for p in _paths():
		if p != Meta.PATH and FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Game.s = {}
	Game.use_slot(1)


func check_migration() -> void:
	_wipe()
	Game.new_run("Lama", "IF", Data.DEFAULT_LOOK)
	var old := FileAccess.get_file_as_string(Game.slot_path(1))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(Game.slot_path(1)), ProjectSettings.globalize_path(Game.LEGACY_PATH))
	check(not FileAccess.file_exists(Game.slot_path(1)), "setup: only the legacy save exists")
	Game._migrate_legacy()
	check(not FileAccess.file_exists(Game.LEGACY_PATH), "the old run.json is moved away")
	check(FileAccess.get_file_as_string(Game.slot_path(1)) == old, "the old run becomes slot 1 unchanged")
	check(Game.slot_info(1).get("name", "") == "Lama", "slot 1 shows the old player")


func check_slots_are_independent() -> void:
	_wipe()
	Game.use_slot(1)
	Game.new_run("Ayu", "IF", Data.DEFAULT_LOOK)
	Game.use_slot(2)
	Game.new_run("Budi", "MN", Data.DEFAULT_LOOK)
	check(Game.slot_info(1).get("name", "") == "Ayu" and Game.slot_info(2).get("name", "") == "Budi", "two slots keep two players")
	check(Game.slot_info(2).get("prodi", "") == "MN", "slot info has the major")
	check(Game.slot_info(3).is_empty(), "slot 3 is still empty")
	Game.use_slot(1)
	check(Game.load_run() and Game.s.name == "Ayu", "loading slot 1 gives Ayu back")
	Game.s.coins = 4242
	Game.save_run()
	Game.use_slot(2)
	check(Game.load_run() and Game.s.name == "Budi" and int(Game.s.coins) != 4242, "saving slot 1 does not touch slot 2")
	check(int(Meta.settings.get("slot", 0)) == 2, "the slot in use is remembered in settings")


func check_free_slot_and_delete() -> void:
	_wipe()
	check(Game.free_slot() == 1, "all empty: first free slot is 1")
	for i in [1, 2, 3]:
		Game.use_slot(i)
		Game.new_run("P%d" % i, "IF", Data.DEFAULT_LOOK)
	check(Game.free_slot() == 0, "all full: no free slot")
	Game.delete_slot(2)
	check(Game.free_slot() == 2 and Game.slot_info(2).is_empty(), "deleting slot 2 frees it")
	check(not Game.slot_info(1).is_empty() and not Game.slot_info(3).is_empty(), "deleting slot 2 keeps 1 and 3")
	Game.use_slot(3)
	Game.load_run()
	Game.clear_run()
	check(Game.slot_info(3).is_empty() and not Game.slot_info(1).is_empty(), "clear_run (ending) empties only the slot in use")
	check(not Game.s.is_empty(), "clear_run keeps the run in memory for the ending screen")


func check_popup() -> void:
	_wipe()
	Game.use_slot(1)
	Game.new_run("Ayu", "IF", Data.DEFAULT_LOOK)
	var fake := FakeMain.new()
	add_child(fake)
	var pop := SaveSlotsPopup.new(fake)
	add_child(pop)
	await get_tree().process_frame
	check(pop.list.get_child_count() == Game.SLOT_COUNT, "the popup lists every slot")
	var row1 := pop.list.get_child(0)
	check(row1.find_child("Delete", true, false) != null, "a saved slot has a delete button")
	check(pop.list.get_child(1).find_child("Delete", true, false) == null, "an empty slot has no delete button")
	pop.pick(2)
	check(Game.slot == 2 and fake.calls.has("goto:create"), "tapping an empty slot starts a new run there")
	fake.calls.clear()
	pop.pick(1)
	check(Game.slot == 1 and Game.s.get("name", "") == "Ayu" and fake.calls.has("resume"), "tapping a saved slot continues it")
	pop.queue_free()
	for i in [2, 3]:
		Game.use_slot(i)
		Game.new_run("P%d" % i, "IF", Data.DEFAULT_LOOK)
	var full := SaveSlotsPopup.new(fake, "new")
	add_child(full)
	fake.calls.clear()
	full.pick(3)
	check(fake.calls.has("modal") and not Game.slot_info(3).is_empty(), "all full: overwriting asks first and keeps the slot until confirmed")
	full.queue_free()
	fake.queue_free()


func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
