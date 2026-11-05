class_name ShopPopup
extends ModalCard
## Tabs: Diamonds (IAP + rewarded), Style (cosmetics), Snacks (consumables), Exchange.

var tab := "style"
var tabs_box: HBoxContainer
var list: VBoxContainer
var wallet: HBoxContainer


func _init(m: Node, start_tab: String = "style") -> void:
	super(m, Loc.T("Toko", "Shop"), 680)
	tab = start_tab
	wallet = Kit.hbox(10)
	body.add_child(wallet)
	tabs_box = Kit.hbox(8)
	body.add_child(tabs_box)
	list = scroll_list(760)
	Meta.changed.connect(_refresh)
	Game.changed.connect(_refresh)
	Iap.prices_changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	for sig in [Meta.changed, Game.changed, Iap.prices_changed]:
		if sig.is_connected(_refresh):
			sig.disconnect(_refresh)


func _refresh() -> void:
	for c in wallet.get_children():
		c.queue_free()
	if not Game.s.is_empty():
		wallet.add_child(Kit.currency_chip("coin", Game.s.coins))
	wallet.add_child(Kit.currency_chip("diamond", Meta.diamonds))
	for c in tabs_box.get_children():
		c.queue_free()
	var tabs := [["diamond", Loc.T("Diamond", "Diamonds")], ["style", Loc.T("Gaya", "Style")]]
	if not Game.s.is_empty():
		tabs += [["snack", Loc.T("Jajan", "Snacks")], ["exchange", Loc.T("Tukar", "Exchange")]]
	for t in tabs:
		var key: String = t[0]
		var b := Kit.free_width(Kit.compact(Kit.button(t[1], Kit.ORANGE if key == tab else Color("ddd5e8"), func():
			tab = key
			_refresh(), 20, 56, false)))
		Kit.set_icon(b, {"diamond": "gem", "style": "shirt", "snack": "cup-soda", "exchange": "arrow-left-right"}[key], 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs_box.add_child(b)
	for c in list.get_children():
		c.queue_free()
	match tab:
		"diamond":
			_diamond_tab()
		"style":
			_style_tab()
		"snack":
			_snack_tab()
		"exchange":
			_exchange_tab()
	if tab != get_meta("anim_tab", ""):
		set_meta("anim_tab", tab)
		Fx.stagger(list, 0.03, 0.05)


func _diamond_tab() -> void:
	var h := row_card(Color("e3f7ea"))
	list.add_child(h.get_parent())
	h.add_child(Icon.make("diamond", 56))
	var d := Kit.dual(Loc.T("Nonton iklan: +%d diamond (sisa %d hari ini)" % [Data.REWARDED_DIAMONDS, Ads.rewarded_left()], "Watch an ad: +%d diamonds (%d left today)" % [Data.REWARDED_DIAMONDS, Ads.rewarded_left()]), 22, Kit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(d)
	var watch := Kit.button(Loc.T("Tonton", "Watch"), Kit.GREEN, func():
		Ads.show_rewarded("shop_diamonds", func(ok: bool):
			if ok:
				Audio.play("diamond")
				Meta.add_diamonds(Data.REWARDED_DIAMONDS)
				main.toast(Loc.T("+%d diamond!" % Data.REWARDED_DIAMONDS, "+%d diamonds!" % Data.REWARDED_DIAMONDS), Kit.CYAN)), 22)
	watch.disabled = Ads.rewarded_left() <= 0
	h.add_child(watch)
	_tiktok_row()
	for pid in Data.IAP_PRODUCTS:
		var p: Dictionary = Data.IAP_PRODUCTS[pid]
		var r := row_card()
		list.add_child(r.get_parent())
		r.add_child(_pack_art(p))
		var col := Kit.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(Kit.dual(p.name, 24, Kit.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		var info := ""
		if p.diamonds > 0:
			info = "%d diamond" % p.diamonds
		if p.has("item"):
			info += " + " + Loc.main(Data.ITEMS[p.item].name)
		col.add_child(Kit.label(info, 20, Kit.INK_SOFT))
		r.add_child(col)
		var owned := not Iap.can_buy(pid)
		var b := Kit.button(Loc.T("Dimiliki", "Owned") if owned else Iap.price_text(pid), Color("b9b2c6") if owned else Kit.BLUE, func(): _confirm_iap(pid), 20)
		b.disabled = owned
		r.add_child(b)
	list.add_child(Kit.label(Loc.main(Iap.status_note()), 18, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_CENTER, true))


## Picture for an IAP pack: a pile that grows with the amount, or the bundled outfit with a gem badge.
func _pack_art(p: Dictionary) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(92, 92)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if p.has("item"):
		var pic := ItemThumbs.rect(main, p.item, 92)
		box.add_child(pic)
		var gem := Icon.make("diamond", 40)
		gem.position = Vector2(54, 54)
		box.add_child(gem)
		return box
	var d: int = p.diamonds
	var spots: Array = [Vector2(18, 18)]
	if d >= 600:
		spots = [Vector2(4, 40), Vector2(40, 40), Vector2(22, 22), Vector2(0, 8), Vector2(42, 6)]
	elif d >= 250:
		spots = [Vector2(4, 36), Vector2(38, 36), Vector2(21, 10)]
	for pos in spots:
		var gem := Icon.make("diamond", 56 if spots.size() == 1 else 48)
		gem.position = pos
		box.add_child(gem)
	return box


func _tiktok_row() -> void:
	var claimed := Meta.tiktok_claimed()
	var h := row_card(Color("ffe8f0"))
	list.add_child(h.get_parent())
	h.add_child(Kit.icon_rect("user-plus", 52, Kit.PINK.darkened(0.1)))
	var text := Loc.T("Follow TikTok %s" % Data.TIKTOK_HANDLE, "Follow %s on TikTok" % Data.TIKTOK_HANDLE)
	if not claimed:
		text = Loc.T("Follow TikTok %s: +%d diamond (sekali)" % [Data.TIKTOK_HANDLE, Data.TIKTOK_DIAMONDS], "Follow %s on TikTok: +%d diamonds (once)" % [Data.TIKTOK_HANDLE, Data.TIKTOK_DIAMONDS])
	var d := Kit.dual(text, 22, Kit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(d)
	var b := Kit.button(Loc.T("Buka", "Open") if claimed else Loc.T("Follow", "Follow"), Color("c9c2d6") if claimed else Kit.PINK, func():
		OS.shell_open(Data.TIKTOK_URL)
		if Meta.claim_tiktok():
			Audio.play("diamond")
			main.toast(Loc.T("Makasih udah follow! +%d diamond" % Data.TIKTOK_DIAMONDS, "Thanks for following! +%d diamonds" % Data.TIKTOK_DIAMONDS), Kit.PINK)
		_refresh(), 22)
	Kit.set_icon(b, "external-link", 22)
	h.add_child(b)


func _confirm_iap(pid: String) -> void:
	var p: Dictionary = Data.IAP_PRODUCTS[pid]
	var box := ModalCard.new(main, Loc.T("Konfirmasi", "Confirm"), 560, true, "compact")
	var price := Iap.price_text(pid)
	box.body.add_child(Kit.dual(Loc.T("Beli %s seharga %s?" % [p.name.id, price], "Buy %s for %s?" % [p.name.en, price]), 24))
	box.body.add_child(Kit.dual(Iap.status_note(), 18, Kit.INK_SOFT))
	box.body.add_child(Kit.button(Loc.T("Beli", "Buy"), Kit.GREEN, func():
		main.close_top_modal()
		Iap.buy(pid)))
	main.open_modal(box)


func _style_tab() -> void:
	list.add_child(Kit.icon_label("sparkles", Loc.main(Loc.T("Ketuk barang untuk mencobanya dulu.", "Tap an item to try it on first.")), 20, Kit.INK_SOFT, Kit.font_bold))
	for id in Data.ITEMS:
		var it: Dictionary = Data.ITEMS[id]
		if it.get("price_c", 1) == 0 or it.get("npc", false) or it.get("limited", false):
			continue
		var r := row_card(Color("fff6d6") if it.get("premium", false) else Color.WHITE)
		list.add_child(r.get_parent())
		Kit.tap(r.get_parent(), func(): _preview(id))
		r.add_child(ItemThumbs.rect(main, id, 92))
		var col := Kit.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col.add_child(Kit.dual(it.name, 24, Kit.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		col.add_child(Kit.label(Loc.main(_slot_name(it.slot)), 18, Kit.INK_SOFT))
		r.add_child(col)
		if Meta.owns(id):
			r.add_child(Kit.chip(Loc.main(Loc.T("Dimiliki", "Owned")), Color("e3f7ea"), Color("17643a"), 20))
			continue
		var right := Kit.vbox(6)
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		right.add_child(price_tag(it, 24))
		var b := Kit.compact(Kit.button(Loc.T("Coba", "Try on"), Kit.ORANGE, func(): _preview(id), 20, 52, false), 14)
		Kit.set_icon(b, "shirt", 20)
		right.add_child(b)
		r.add_child(right)


func _snack_tab() -> void:
	for id in Data.CONSUMABLES:
		var c: Dictionary = Data.CONSUMABLES[id]
		var r := row_card()
		list.add_child(r.get_parent())
		Kit.tap(r.get_parent(), func(): _preview(id))
		r.add_child(ItemThumbs.rect(main, id, 84))
		var col := Kit.vbox(2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col.add_child(Kit.dual(c.name, 24, Kit.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		var fxs := []
		for f in Kit.fx_text(c.fx):
			fxs.append(f.text)
		col.add_child(Kit.label(", ".join(fxs), 18, Color("17643a")))
		r.add_child(col)
		var right := Kit.vbox(6)
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		right.add_child(price_tag(c, 24))
		right.add_child(Kit.compact(Kit.button(Loc.T("Beli", "Buy"), Kit.ORANGE, func():
			var res := Game.buy_consumable(id)
			Audio.play("spend" if res.ok else "error", -3.0)
			main.toast(res.msg, Kit.GREEN if res.ok else Kit.RED), 20, 52, false), 14))
		r.add_child(right)


func _preview(id: String) -> void:
	main.open_modal(ItemPreview.new(main, id, self))


## Coin/diamond price with its icon (items and snacks).
static func price_tag(def: Dictionary, size: int = 24) -> HBoxContainer:
	var is_d := def.has("price_d")
	var h := Kit.hbox(4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(Icon.make("diamond" if is_d else "coin", int(size * 1.25)))
	h.add_child(Kit.label(Kit.fmt(int(def.price_d if is_d else def.price_c)), size, Kit.INK, Kit.font_bold))
	return h


func _exchange_tab() -> void:
	var ex: Dictionary = Data.DIAMOND_TO_COIN
	var r := row_card()
	list.add_child(r.get_parent())
	r.add_child(Icon.make("diamond", 48))
	r.add_child(Kit.label("%d  >  " % ex.diamonds, 28, Kit.INK, Kit.font_bold))
	r.add_child(Icon.make("coin", 48))
	var l := Kit.label(Kit.fmt(ex.coins), 28, Kit.INK, Kit.font_bold)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	r.add_child(Kit.button(Loc.T("Tukar", "Exchange"), Kit.GREEN, func():
		var res := Game.exchange_diamonds()
		main.toast(res.msg, Kit.GREEN if res.ok else Kit.RED), 20))
	list.add_child(Kit.dual(Loc.T("Darurat UKT? Diamond bisa ditukar jadi koin.", "Tuition emergency? Diamonds can be exchanged for coins."), 20, Kit.INK_SOFT))


static func _slot_name(slot: String) -> Dictionary:
	return {
		"hair": Loc.T("Rambut", "Hair"), "top": Loc.T("Atasan", "Top"), "head": Loc.T("Topi", "Hat"),
		"face": Loc.T("Kacamata", "Glasses"), "back": Loc.T("Tas", "Bag"), "aura": Loc.T("Aura", "Aura"),
	}.get(slot, Loc.T(slot, slot))
