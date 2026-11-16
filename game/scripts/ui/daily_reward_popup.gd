class_name DailyRewardPopup
extends ModalCard
## Daily login reward (7-day streak) plus the comeback gift after a few days away. Opens on the title screen.

var preview: Dictionary
var claim_btn: Button


static func should_open() -> bool:
	return Retention.daily_preview(Meta.settings, Time.get_date_string_from_system()).can


func _init(m: Node) -> void:
	super(m, Loc.T("Hadiah Harian", "Daily Reward"), 660, true, "compact")
	preview = Retention.daily_preview(Meta.settings, Time.get_date_string_from_system())
	if int(preview.get("comeback", 0)) > 0:
		var back := Kit.panel(Color("ffe6ef"), 20, 14)
		back.add_child(Kit.dual(Loc.T("Akhirnya balik juga! Kampus sepi tanpa kamu. Bonus comeback +%d Diamond." % preview.comeback,
			"You're back! Campus felt empty without you. Comeback bonus +%d Diamonds." % preview.comeback), 22, Color("a3264f"), HORIZONTAL_ALIGNMENT_CENTER, true))
		body.add_child(back)
	body.add_child(Kit.label(Loc.main(Loc.T("Masuk tiap hari biar hadiahnya makin gede. Hari ke-7 paling banyak!", "Log in every day for bigger rewards. Day 7 is the biggest!")), 21, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_CENTER, true))
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	body.add_child(row)
	for i in Retention.STREAK.size():
		row.add_child(_tile(i + 1))
	var total: int = int(preview.get("diamonds", 0)) + int(preview.get("comeback", 0))
	claim_btn = Kit.button(Loc.T("Ambil +%d Diamond" % total, "Claim +%d Diamonds" % total), Kit.GREEN, claim, 26)
	claim_btn.name = "ClaimDaily"
	Kit.set_icon(claim_btn, "gift", 26)
	claim_btn.disabled = not preview.get("can", false)
	body.add_child(claim_btn)


func _tile(day: int) -> Control:
	var today: bool = day == int(preview.get("day", 1))
	var done: bool = day < int(preview.get("day", 1))
	var p := Kit.panel(Kit.YELLOW if today else (Color("d8f5e3") if done else Color.WHITE), 16, 8)
	p.custom_minimum_size = Vector2(78, 96)
	var v := Kit.vbox(2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	v.add_child(Kit.label(Loc.main(Loc.T("Hari %d", "Day %d")) % day, 16, Kit.INK, Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(Kit.icon_rect("gem", 26 if day < 7 else 34, Kit.CYAN))
	v.add_child(Kit.label("+%d" % Retention.STREAK[day - 1], 20, Kit.INK, Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER))
	if today:
		Fx.pulse(p, 1.08)
	return p


func claim() -> void:
	var p := Retention.daily_claim(Meta.settings, Time.get_date_string_from_system())
	if not p.get("can", false):
		return
	var total: int = int(p.diamonds) + int(p.comeback)
	Meta.add_diamonds(total)
	Meta.save_meta()
	Audio.play("levelup", -3.0)
	main.toast(Loc.T("+%d Diamond! Besok balik lagi ya." % total, "+%d Diamonds! Come back tomorrow." % total), Kit.CYAN, 2.6)
	main.close_top_modal()
