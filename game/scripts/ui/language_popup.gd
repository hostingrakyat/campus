class_name LanguagePopup
extends PanelContainer
## First-launch language choice (owner rule): Bahasa Indonesia or English, changeable later in Settings.

signal chosen

var main: Node


func _init(m: Node) -> void:
	main = m
	add_theme_stylebox_override("panel", Kit.card_style(Kit.PAPER, 32))
	custom_minimum_size = Vector2(620, 0)
	var v := Kit.vbox(18)
	add_child(v)
	var t := Kit.title("Pilih bahasa / Choose language", 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var id_btn := Kit.button("Bahasa Indonesia", Kit.RED, func(): pick(Loc.Mode.DUAL_ID), 30, 96, false)
	id_btn.name = "LangID"
	Kit.set_icon(id_btn, "languages", 30)
	v.add_child(id_btn)
	var en_btn := Kit.button("English", Kit.BLUE, func(): pick(Loc.Mode.DUAL_EN), 30, 96, false)
	en_btn.name = "LangEN"
	Kit.set_icon(en_btn, "languages", 30)
	v.add_child(en_btn)
	var note := Kit.label("Subtitle bahasa lain bisa diatur di Pengaturan. / You can change subtitles in Settings.", 18, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_CENTER, true)
	v.add_child(note)


func pick(mode: int) -> void:
	Loc.set_mode(mode)
	Meta.settings["lang_chosen"] = true
	Meta.save_meta()
	main.close_top_modal()
	chosen.emit()
