class_name LeaderboardResult
extends PanelContainer
## Ending-screen card: the run's Skor Sigma, then its world / weekly / country rank once the server answers,
## or a Join button when the player has no leaderboard profile yet.

var main: Node
var score := 0
var lines: VBoxContainer


func _init(m: Node, run_score: int) -> void:
	main = m
	score = run_score
	name = "LeaderboardResult"
	add_theme_stylebox_override("panel", Kit.card_style(Color("f1ebff"), 22, false))
	var v := Kit.vbox(8)
	add_child(v)
	var h := Kit.hbox(10)
	v.add_child(h)
	h.add_child(Kit.icon_rect("trophy", 34, Kit.GOLD))
	var t := Kit.label(Loc.main(Loc.T("Skor Sigma: %s", "Sigma Score: %s")) % Kit.fmt(score), 26, Kit.INK, Kit.font_bold)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var open := Kit.button(Loc.T("Lihat", "View"), Kit.PURPLE, func(): main.open_modal(LeaderboardPopup.new(main)), 20, 52, false)
	open.name = "OpenLeaderboard"
	h.add_child(open)
	lines = Kit.vbox(6)
	v.add_child(lines)


func _ready() -> void:
	Leaderboard.submitted.connect(on_submitted)
	refresh()


func refresh() -> void:
	_clear()
	if not Leaderboard.has_profile():
		_line(Loc.T("Bikin nickname biar skormu masuk leaderboard!", "Pick a nickname to put your score on the leaderboard!"), Kit.INK_SOFT)
		var join := Kit.button(Loc.T("Ikutan Leaderboard", "Join the Leaderboard"), Kit.ORANGE, _open_profile, 22, 60, false)
		join.name = "JoinLeaderboard"
		lines.add_child(join)
	elif Leaderboard.busy or Leaderboard.has_pending():
		_line(Loc.T("Ngirim skor...", "Sending score..."), Kit.INK_SOFT)


func on_submitted(result: Dictionary) -> void:
	if not is_inside_tree():
		return
	_clear()
	var data: Dictionary = result.get("data", {})
	var err := String(result.get("error", ""))
	var code := int(result.get("code", 0))
	if bool(result.get("ok", false)) and data.get("all") is Dictionary:
		var week: Variant = data.get("week")
		var country: Variant = data.get("country")
		_line(Loc.T("Peringkat dunia #%d  ·  minggu ini #%d" % [int(data.all.rank), int(week.rank) if week is Dictionary else 0],
			"World rank #%d  ·  this week #%d" % [int(data.all.rank), int(week.rank) if week is Dictionary else 0]), Kit.PURPLE)
		if country is Dictionary:
			var cn := Leaderboard.country_name(String(Leaderboard.profile().get("country", "")))
			_line(Loc.T("#%d di %s" % [int(country.rank), cn], "#%d in %s" % [int(country.rank), cn]), Kit.INK_SOFT)
		if int(data.all.score) > score:
			_line(Loc.T("Rekor kamu tetap %s." % Kit.fmt(int(data.all.score)), "Your best stays %s." % Kit.fmt(int(data.all.score))), Kit.INK_SOFT)
	elif err.begins_with("nickname_"):
		_line(ProfilePopup.error_text(err), Color("b4372f"))
		lines.add_child(Kit.button(Loc.T("Ganti nickname", "Change nickname"), Kit.ORANGE, _open_profile, 22, 60, false))
	elif code == 0 or code == 429 or code >= 500:
		_line(Loc.T("Lagi offline. Skormu dikirim nanti otomatis.", "Offline. Your score will be sent automatically later."), Kit.INK_SOFT)
	else:
		_line(Loc.T("Skor ini nggak bisa masuk leaderboard.", "This score couldn't go on the leaderboard."), Kit.INK_SOFT)


func _open_profile() -> void:
	var dlg := ProfilePopup.new(main)
	dlg.saved.connect(func():
		if is_inside_tree():
			refresh())
	main.open_modal(dlg)


func _clear() -> void:
	for c in lines.get_children():
		c.queue_free()


func _line(pair: Dictionary, color: Color) -> void:
	lines.add_child(Kit.label(Loc.main(pair), 21, color, Kit.font_bold, HORIZONTAL_ALIGNMENT_LEFT, true))
