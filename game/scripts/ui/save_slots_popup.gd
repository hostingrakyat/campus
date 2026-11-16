class_name SaveSlotsPopup
extends ModalCard
## Three save slots: continue any saved college life, start a new one in an empty slot, or delete one.
## mode "new": every slot starts a new run (a full slot asks before it is overwritten).

var mode := "browse"
var list: VBoxContainer


func _init(m: Node, mode_kind: String = "browse") -> void:
	super(m, Loc.T("Slot Simpanan", "Save Slots"), 640, true, "compact")
	mode = mode_kind
	var hint := Loc.T("Pilih slot buat lanjut atau mulai kuliah baru. Progres kesimpen otomatis.", "Pick a slot to continue or start a new college life. Progress saves automatically.")
	if mode == "new":
		hint = Loc.T("Semua slot udah penuh. Pilih satu buat ditimpa.", "All slots are full. Pick one to overwrite.")
	body.add_child(Kit.label(Loc.main(hint), 22, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
	list = Kit.vbox(12)
	body.add_child(list)
	refresh()


func refresh() -> void:
	for c in list.get_children():
		c.queue_free()
	for i in range(1, Game.SLOT_COUNT + 1):
		list.add_child(_row(i))


func _row(i: int) -> Control:
	var info := Game.slot_info(i)
	var row := Kit.hbox(10)
	row.name = "Slot%d" % i
	var label: Dictionary
	var color: Color
	if info.is_empty():
		label = Loc.T("Slot %d · Kosong, mulai baru" % i, "Slot %d · Empty, start new" % i)
		color = Kit.BLUE
	else:
		label = Loc.T("Slot %d · %s · %s · Semester %d" % [i, info.name, info.prodi, info.sem], "Slot %d · %s · %s · Semester %d" % [i, info.name, info.prodi, info.sem])
		color = Kit.ORANGE if mode == "new" else Kit.GREEN
	var b := Kit.button(label, color, func(): pick(i), 22, 0, false)
	b.name = "Pick"
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	if not info.is_empty() and mode != "new":
		var del := Kit.button("", Kit.RED, func(): _confirm_delete(i), 22, 0, false)
		del.name = "Delete"
		Kit.set_icon(del, "x", 26)
		del.custom_minimum_size.x = 72
		row.add_child(del)
	return row


## Tapping a slot: a saved run continues, an empty slot (or any slot in "new" mode) starts a new run there.
func pick(i: int) -> void:
	var filled := not Game.slot_info(i).is_empty()
	if filled and mode == "new":
		_confirm(Loc.T("Timpa slot %d? Progres di slot ini hilang." % i, "Overwrite slot %d? Its progress will be lost." % i), func():
			Game.delete_slot(i)
			_start_new(i))
		return
	if filled:
		Game.use_slot(i)
		if Game.load_run():
			main.close_top_modal()
			main.resume()
		return
	_start_new(i)


func _start_new(i: int) -> void:
	Game.use_slot(i)
	main.close_top_modal()
	main.goto("create")


func _confirm_delete(i: int) -> void:
	_confirm(Loc.T("Hapus slot %d? Ini nggak bisa dibalikin." % i, "Delete slot %d? This can't be undone." % i), func():
		Game.delete_slot(i)
		refresh())


func _confirm(question: Dictionary, on_yes: Callable) -> void:
	var box := Kit.panel(Kit.PAPER, 30, 26)
	box.custom_minimum_size = Vector2(600, 0)
	var v := Kit.vbox(16)
	box.add_child(v)
	v.add_child(Kit.dual(question, 26, Kit.INK, HORIZONTAL_ALIGNMENT_CENTER, true))
	v.add_child(Kit.button(Loc.T("Ya", "Yes"), Kit.RED, func():
		main.close_top_modal()
		on_yes.call()))
	v.add_child(Kit.button(Loc.T("Batal", "Cancel"), Color("8a8398"), func(): main.close_top_modal()))
	main.open_modal(box)
