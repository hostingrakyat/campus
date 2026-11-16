class_name ProfilePopup
extends ModalCard
## Leaderboard profile: a public nickname plus a country flag, with child-safety hints.

signal saved

const ERRORS := {
	"nickname_length": {"id": "Nickname 3-16 huruf ya.", "en": "Nickname must be 3-16 characters."},
	"nickname_characters": {"id": "Pakai huruf, angka, spasi, titik, - atau _ aja.", "en": "Use letters, numbers, spaces, dots, - or _ only."},
	"nickname_letters": {"id": "Nickname harus ada hurufnya.", "en": "Your nickname needs at least one letter."},
	"nickname_contact": {"id": "Jangan pakai nomor HP atau kontak.", "en": "No phone numbers or contacts, please."},
	"nickname_banned": {"id": "Nickname itu nggak boleh. Ganti yang lain ya.", "en": "That nickname isn't allowed. Pick another one."},
	"bad_country": {"id": "Pilih benderamu dulu.", "en": "Pick your flag first."},
}

var field: LineEdit
var search: LineEdit
var list: ItemList
var error: Label
var chosen: Label
var country := ""


static func error_text(code: String) -> Dictionary:
	return ERRORS.get(code, Loc.T("Nickname ditolak. Coba yang lain.", "Nickname rejected. Try another one."))


func _init(m: Node) -> void:
	super(m, Loc.T("Profil Leaderboard", "Leaderboard Profile"), 660, true, "compact")
	var p := Leaderboard.profile()
	country = String(p.get("country", Leaderboard.default_country()))
	if not Leaderboard.is_country(country):
		country = Leaderboard.default_country()
	body.add_child(Kit.label(Loc.main(Loc.T("Nickname (keliatan sama semua pemain)", "Nickname (everyone can see it)")), 22, Kit.INK, Kit.font_bold))
	field = LineEdit.new()
	field.name = "Nickname"
	field.max_length = int(Leaderboard.config.get("nickname_max", 16))
	var last_name := String(Game.s.get("name", "")) if Game.s is Dictionary else ""
	field.text = String(p.get("nickname", last_name.left(field.max_length)))
	field.placeholder_text = Loc.main(Loc.T("Contoh: Budi Sigma", "e.g. Budi Sigma"))
	field.custom_minimum_size.y = 68
	field.text_changed.connect(func(_t: String): error.text = "")
	body.add_child(field)
	body.add_child(Kit.label(Loc.main(Loc.T("Jangan pakai nama lengkap, nomor HP, atau kata kasar.",
		"Don't use your full name, phone number or rude words.")), 19, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
	chosen = Kit.label("", 22, Kit.PURPLE, Kit.font_bold)
	body.add_child(chosen)
	search = LineEdit.new()
	search.name = "CountrySearch"
	search.placeholder_text = Loc.main(Loc.T("Cari negara...", "Search country..."))
	search.custom_minimum_size.y = 60
	search.text_changed.connect(func(_t: String): _fill())
	body.add_child(search)
	list = ItemList.new()
	list.name = "Countries"
	list.custom_minimum_size.y = 320
	list.fixed_icon_size = Vector2i(48, 36)
	list.add_theme_font_size_override("font_size", 22)
	for c in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		list.add_theme_color_override(c, Kit.INK)
	list.add_theme_stylebox_override("panel", Kit.card_style(Color.WHITE, 18, false))
	list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var sel := Kit.card_style(Color("ffe9a8"), 12, false)
	for s in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		list.add_theme_stylebox_override(s, sel)
	list.add_theme_stylebox_override("hovered", Kit.card_style(Color("f3eefc"), 12, false))
	list.add_theme_color_override("guide_color", Color("ece7f2"))
	list.add_theme_constant_override("v_separation", 10)
	list.item_selected.connect(func(i: int): country = String(list.get_item_metadata(i)); _show_choice())
	body.add_child(list)
	error = Kit.label("", 20, Color("b4372f"), Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER, true)
	body.add_child(error)
	var save := Kit.button(Loc.T("Simpan", "Save"), Kit.GREEN, save_profile, 24)
	save.name = "SaveProfile"
	body.add_child(save)
	_fill()
	_show_choice()


func _fill() -> void:
	var needle := search.text.strip_edges().to_lower()
	list.clear()
	for entry: Dictionary in Leaderboard.countries:
		var label := Loc.main(entry)
		if needle != "" and not label.to_lower().contains(needle) and String(entry.code).to_lower() != needle:
			continue
		var i := list.add_item(label, Leaderboard.flag(String(entry.code)))
		list.set_item_metadata(i, entry.code)
		if entry.code == country:
			list.select(i)


func _show_choice() -> void:
	chosen.text = Loc.main(Loc.T("Bendera: %s", "Flag: %s")) % Leaderboard.country_name(country)


## Returns "" when saved, otherwise the problem code (also shown in the card).
func save_profile() -> String:
	var problem := Leaderboard.set_profile(field.text, country)
	if problem != "":
		error.text = Loc.main(error_text(problem))
		Audio.play("tick", -4.0)
		return problem
	saved.emit()
	main.close_top_modal()
	return ""
