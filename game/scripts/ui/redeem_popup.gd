class_name RedeemPopup
extends ModalCard
## Settings > Kode Hadiah / Gift Code: type a booth code (ITK expo, see RedeemCodes) to unlock the
## ITK limited outfit. Each code works once per save.

var field: LineEdit
var status: Label
var reward_box: VBoxContainer
var last_result := ""


func _init(m: Node) -> void:
	super(m, Loc.T("Kode Hadiah", "Gift Code"), 640, true, "compact")
	body.add_child(Kit.label(Loc.main(Loc.T("Dapet kode dari booth atau event? Ketik di sini (15 huruf/angka), hadiahnya langsung masuk.", "Got a code from the booth or an event? Type it here (15 letters/numbers) to claim the gift.")), 22, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
	field = LineEdit.new()
	field.name = "GiftCode"
	field.max_length = 32
	field.placeholder_text = "XXXXX-XXXXX-XXXXX"
	field.custom_minimum_size.y = 72
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.text_changed.connect(func(_t: String): status.text = "")
	field.text_submitted.connect(func(_t: String): claim())
	body.add_child(field)
	var b := Kit.button(Loc.T("Klaim", "Claim"), Kit.ORANGE, claim, 26)
	Kit.set_icon(b, "gift", 26)
	body.add_child(b)
	status = Kit.label("", 22, Kit.INK, Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER, true)
	body.add_child(status)
	reward_box = Kit.vbox(8)
	reward_box.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(reward_box)


func claim() -> void:
	last_result = RedeemCodes.claim(field.text)
	var ok := last_result == RedeemCodes.OK
	status.text = Loc.main(RedeemCodes.message(last_result, ok and not Game.s.is_empty()))
	status.add_theme_color_override("font_color", Color("17643a") if ok else Color("b4372f"))
	Audio.play("pop" if ok else "tick", -2.0)
	if ok:
		field.text = ""
		_show_reward()


## Shows the unlocked outfit on the player's own character with its LIMITED tag.
func _show_reward() -> void:
	for c in reward_box.get_children():
		c.queue_free()
	var pic := ItemThumbs.rect(main, Data.ITK_LIMITED_ITEM, 200)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reward_box.add_child(pic)
	reward_box.add_child(Kit.dual(Data.ITEMS[Data.ITK_LIMITED_ITEM].name, 24, Kit.INK, HORIZONTAL_ALIGNMENT_CENTER, true))
	var chip := Kit.chip("LIMITED ITK", Color("1b2440"), Color("f4b758"), 20, "star")
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reward_box.add_child(chip)
