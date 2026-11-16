class_name LeaderboardPopup
extends ModalCard
## Online leaderboard (own server, see autoload Leaderboard): this week, all time and my country,
## with flags and the player's own rank. Score = Skor Sigma.

const TABS := [
	["week", "", {"id": "Minggu Ini", "en": "This Week"}],
	["all", "", {"id": "Sepanjang Masa", "en": "All Time"}],
	["all", "mine", {"id": "Negaraku", "en": "My Country"}],
]
const MEDALS := [Color("ffb020"), Color("9aa6b2"), Color("d58a4a")]

var tab := 0
var rows: VBoxContainer
var status: Label
var mine: Label
var profile_row: HBoxContainer
var tab_buttons: Array[Button] = []
var _ticket := 0


func _init(m: Node) -> void:
	super(m, Loc.T("Leaderboard", "Leaderboard"), 680, true, "full")
	body.add_child(Kit.label(Loc.main(Loc.T("Skor Sigma = IPK x1000, +1000 kalau lulus, +100 tiap semester lebih cepat.",
		"Sigma Score = GPA x1000, +1000 for graduating, +100 for every semester faster.")), 19, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
	profile_row = Kit.hbox(10)
	body.add_child(profile_row)
	var tabs := Kit.hbox(8)
	body.add_child(tabs)
	for i in TABS.size():
		var b := Kit.button(TABS[i][2], Kit.PURPLE, func(): select_tab(i), 20, 60, false)
		b.name = "Tab%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
		tab_buttons.append(b)
	status = Kit.label("", 22, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_CENTER, true)
	body.add_child(status)
	rows = scroll_list()
	rows.name = "Rows"
	mine = Kit.label("", 22, Kit.PURPLE, Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER, true)
	body.add_child(mine)
	Leaderboard.profile_synced.connect(_on_synced)


func _ready() -> void:
	_show_profile()
	select_tab(0)


func select_tab(i: int) -> void:
	tab = i
	for j in tab_buttons.size():
		Kit.style_button(tab_buttons[j], Kit.PURPLE if j == i else Color("c9c2d6"))
	reload()


func reload() -> void:
	_ticket += 1
	var ticket := _ticket
	for c in rows.get_children():
		c.queue_free()
	status.text = Loc.main(Loc.T("Memuat...", "Loading..."))
	status.show()
	mine.text = ""
	var t: Array = TABS[tab]
	var country := ""
	if t[1] == "mine":
		country = String(Leaderboard.profile().get("country", Leaderboard.default_country()))
		if not Leaderboard.is_country(country):
			country = Leaderboard.default_country()
	Leaderboard.fetch_top(String(t[0]), country, func(data: Dictionary):
		if ticket == _ticket and is_inside_tree():
			show_rows(data))


func show_rows(data: Dictionary) -> void:
	for c in rows.get_children():
		c.queue_free()
	if data.is_empty():
		status.text = Loc.main(Loc.T("Lagi offline. Coba lagi nanti ya.", "You're offline. Try again later."))
		status.show()
		return
	var list: Array = data.get("rows", [])
	status.visible = list.is_empty()
	status.text = Loc.main(Loc.T("Belum ada yang masuk. Jadilah yang pertama!", "Nobody here yet. Be the first!"))
	for r in list:
		if r is Dictionary:
			rows.add_child(_row(r))
	var me: Variant = data.get("me")
	mine.text = Loc.main(Loc.T("Peringkatmu: #%d  (%s)", "Your rank: #%d  (%s)")) % [int(me.rank), Kit.fmt(int(me.score))] if me is Dictionary \
		else Loc.main(Loc.T("Selesaikan satu run buat masuk leaderboard.", "Finish a run to get on the board."))


func _row(r: Dictionary) -> Control:
	var own := bool(r.get("me", false))
	var p := Kit.panel(Color("fff3c4") if own else Color.WHITE, 20, 12)
	var h := Kit.hbox(10)
	p.add_child(h)
	var rank := int(r.get("rank", 0))
	var place := Kit.label("#%d" % rank, 24, MEDALS[rank - 1] if rank >= 1 and rank <= 3 else Kit.INK_SOFT, Kit.font_bold)
	place.custom_minimum_size.x = 64
	h.add_child(place)
	h.add_child(_flag_rect(String(r.get("country", "")), Vector2(44, 33)))
	var nick := Kit.label(String(r.get("nickname", "")) + (Loc.main(Loc.T("  (kamu)", "  (you)")) if own else ""), 22, Kit.INK, Kit.font_bold if own else null)
	nick.clip_text = true
	nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nick.custom_minimum_size.x = 80
	h.add_child(nick)
	if bool(r.get("odd", false)):
		h.add_child(Kit.icon_rect("graduation-cap", 26, Kit.GREEN))
	h.add_child(Kit.label(Kit.fmt(int(r.get("score", 0))), 22, Kit.PURPLE, Kit.font_bold, HORIZONTAL_ALIGNMENT_RIGHT))
	return p


func _show_profile() -> void:
	for c in profile_row.get_children():
		c.queue_free()
	var p := Leaderboard.profile()
	var has := Leaderboard.has_profile()
	if has:
		profile_row.add_child(_flag_rect(String(p.country), Vector2(48, 36)))
		var n := Kit.label(String(p.nickname), 24, Kit.INK, Kit.font_bold)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		profile_row.add_child(n)
	else:
		profile_row.add_child(Kit.label(Loc.main(Loc.T("Bikin nickname + bendera biar skormu masuk.", "Pick a nickname + flag to get your score on the board.")),
			20, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
		profile_row.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edit := Kit.button(Loc.T("Ubah", "Edit") if has else Loc.T("Ikutan", "Join"), Kit.ORANGE, open_profile, 20, 56, false)
	edit.name = "EditProfile"
	profile_row.add_child(edit)


func open_profile() -> void:
	var dlg := ProfilePopup.new(main)
	dlg.saved.connect(func():
		if is_inside_tree():
			_show_profile()
			reload())
	main.open_modal(dlg)


func _on_synced() -> void:
	if is_inside_tree():
		_show_profile()
		reload()


static func _flag_rect(code: String, px: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Leaderboard.flag(code)
	r.custom_minimum_size = px
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r
