class_name ItemPreview
extends ModalCard
## Try before you buy. Cosmetics: the player's own character wears the item in the 3D world and the
## camera moves in (the shop window steps aside until this closes). Snacks: a big picture with effects.

var id: String
var shop: Control
var is_item := false
var _look_before: Dictionary = {}
var _prodi_before := "IF"
var _rot_before := 0.0
var _cam_before: Dictionary = {}
var _screen_hidden: Control
var _actions: VBoxContainer


func _init(m: Node, item_id: String, shop_popup: Control = null) -> void:
	id = item_id
	shop = shop_popup
	is_item = Data.ITEMS.has(id)
	var def: Dictionary = Data.ITEMS[id] if is_item else Data.CONSUMABLES[id]
	super(m, def.name, 640, true, "lower" if is_item else "compact")
	var row := Kit.hbox(16)
	body.add_child(row)
	row.add_child(ItemThumbs.rect(m, id, 120 if is_item else 200))
	var col := Kit.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(col)
	if is_item:
		col.add_child(Kit.label(Loc.main(ShopPopup._slot_name(def.slot)), 22, Kit.INK_SOFT, Kit.font_bold))
	else:
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 6)
		for f in Kit.fx_text(def.fx):
			chips.add_child(Kit.chip(f.text, Color("e3f7ea"), Color("17643a"), 22))
		col.add_child(chips)
	col.add_child(ShopPopup.price_tag(def, 30))
	_actions = Kit.vbox(10)
	body.add_child(_actions)
	_build_actions()


func _ready() -> void:
	if not is_item:
		return
	var w: CampusWorld = main.world
	var p: VinylChar = w.player
	_look_before = p.look.duplicate()
	_prodi_before = p.prodi
	_rot_before = p.rotation.y
	_cam_before = w.cam_state()
	_wear(p)
	var slot: String = Data.ITEMS[id].slot
	# Camera yaw is 38°: face it, or turn around for bags.
	p.rotation.y = deg_to_rad(38.0) + (PI * 0.8 if slot == "back" else 0.0)
	p.hop()
	# The window covers the lower 58%: keep the whole outfit (or the head, for head items) above it.
	var head_item := slot in ["hair", "head", "face"]
	w.focus(p.position + Vector3(0, 1.4 if head_item else 0.95, 0), 4.0 if head_item else 6.5, false, 0.22)
	# Clear the stage: the shop window and screen UI would cover the character.
	if is_instance_valid(shop) and shop.get_parent():
		shop.get_parent().visible = false
	if main.screen and main.screen.visible:
		_screen_hidden = main.screen
		_screen_hidden.visible = false


func _exit_tree() -> void:
	if not is_item:
		return
	var w: CampusWorld = main.world
	var p: VinylChar = w.player
	var look: Dictionary = Game.s.look if not Game.s.is_empty() else _look_before
	p.build(look, Game.s.get("prodi", _prodi_before) if not Game.s.is_empty() else _prodi_before)
	p.rotation.y = _rot_before
	w.restore_cam(_cam_before)
	if is_instance_valid(shop) and shop.get_parent():
		shop.get_parent().visible = true
	if is_instance_valid(_screen_hidden):
		_screen_hidden.visible = true


func _wear(p: VinylChar) -> void:
	var look := _look_before.duplicate()
	var slot: String = Data.ITEMS[id].slot
	look[slot] = id
	if slot == "hair":
		look["head"] = "head_none"
	p.build(look, _prodi_before)


func _build_actions() -> void:
	for c in _actions.get_children():
		c.queue_free()
	if is_item and Meta.owns(id):
		_actions.add_child(Kit.chip(Loc.main(Loc.T("Sudah dimiliki", "Already owned")), Color("e3f7ea"), Color("17643a"), 22))
		if not Game.s.is_empty() and Game.s.look.get(Data.ITEMS[id].slot, "") != id:
			_actions.add_child(Kit.button(Loc.T("Pakai sekarang", "Wear it now"), Kit.BLUE, func():
				Game.equip(id)
				Audio.play("pop", -2.0)
				main.close_top_modal(), 24))
	else:
		_actions.add_child(Kit.button(Loc.T("Beli", "Buy"), Kit.ORANGE, _buy, 26, 76))
	_actions.add_child(Kit.button(Loc.T("< Kembali ke Toko", "< Back to Shop"), Color("8a8398"), func(): main.close_top_modal(), 22))


func _buy() -> void:
	if is_item:
		var is_d: bool = Data.ITEMS[id].has("price_d")
		var res := Game.buy_item(id)
		Audio.play(("diamond" if is_d else "spend") if res.ok else "error", -2.0)
		if res.ok:
			Audio.play("unlock", -10.0)
			main.world.player.hop()
			if Game.s.is_empty():
				main.toast(res.msg, Kit.GREEN)
			else:
				# Bought while trying it on: keep it on.
				Game.equip(id)
				main.toast(Loc.T("Dibeli dan langsung dipakai!", "Bought and wearing it!"), Kit.GREEN)
			_build_actions()
		else:
			main.toast(res.msg, Kit.RED)
		return
	var r := Game.buy_consumable(id)
	Audio.play("spend" if r.ok else "error", -3.0)
	main.toast(r.msg, Kit.GREEN if r.ok else Kit.RED)
	if r.ok:
		main.close_top_modal()
