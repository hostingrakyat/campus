class_name InvitePopup
extends ModalCard
## Invite friends: share your personal code with the Play Store link; a friend who types it gets Diamonds,
## and sharing your code the first time gives you Diamonds too (once per install, no server needed).

var field: LineEdit
var status: Label


static func my_code() -> String:
	return Retention.invite_code(OS.get_unique_id() if OS.get_unique_id() != "" else str(Meta.settings.get("install_seed", "x")))


func _init(m: Node) -> void:
	super(m, Loc.T("Ajak Teman", "Invite Friends"), 640, true, "compact")
	if not Meta.settings.has("install_seed"):
		Meta.settings["install_seed"] = str(randi())
		Meta.save_meta()
	body.add_child(Kit.label(Loc.main(Loc.T("Ajak temen satu kelas main bareng! Temanmu dapet +%d Diamond pakai kodemu, kamu dapet +%d Diamond pas pertama bagiin kode." % [Retention.FRIEND_DIAMONDS, Retention.INVITER_DIAMONDS],
		"Invite your classmates! Your friend gets +%d Diamonds with your code, you get +%d Diamonds the first time you share it." % [Retention.FRIEND_DIAMONDS, Retention.INVITER_DIAMONDS])), 21, Kit.INK_SOFT, null, HORIZONTAL_ALIGNMENT_LEFT, true))
	var code_box := Kit.panel(Color("fff3c4"), 20, 12)
	var code := Kit.title(my_code(), 52, Kit.INK)
	code.name = "MyCode"
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_box.add_child(code)
	body.add_child(code_box)
	var share := Kit.button(Loc.T("Bagikan kode", "Share my code"), Kit.GREEN, share_code, 24)
	share.name = "ShareCode"
	Kit.set_icon(share, "user-plus", 24)
	body.add_child(share)
	body.add_child(Kit.label(Loc.main(Loc.T("Punya kode dari teman?", "Got a code from a friend?")), 22, Kit.INK, Kit.font_bold))
	field = LineEdit.new()
	field.name = "FriendCode"
	field.max_length = 12
	field.placeholder_text = "ABCDEFG"
	field.custom_minimum_size.y = 68
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(field)
	body.add_child(Kit.button(Loc.T("Pakai kode teman", "Use friend's code"), Kit.ORANGE, redeem, 22))
	status = Kit.label("", 21, Kit.INK, Kit.font_bold, HORIZONTAL_ALIGNMENT_CENTER, true)
	body.add_child(status)


func share_code() -> void:
	var text := Loc.main(Loc.T("Main Mahasigma Simulator bareng gw! Pakai kode %s biar dapet +%d Diamond. %s",
		"Play Mahasigma Simulator with me! Use code %s for +%d Diamonds. %s")) % [my_code(), Retention.FRIEND_DIAMONDS, Services.store_url()]
	Services.share_text(text)
	if not Meta.settings.get("invite_rewarded", false):
		Meta.settings["invite_rewarded"] = true
		Meta.add_diamonds(Retention.INVITER_DIAMONDS)
		Meta.save_meta()
		main.toast(Loc.T("+%d Diamond buat kamu. Makasih udah ngajak!" % Retention.INVITER_DIAMONDS, "+%d Diamonds for you. Thanks for inviting!" % Retention.INVITER_DIAMONDS), Kit.CYAN, 2.6)


func redeem() -> String:
	var r := Retention.redeem_friend(Meta.settings, field.text, my_code())
	var msg: Dictionary = {
		"ok": Loc.T("Berhasil! +%d Diamond." % Retention.FRIEND_DIAMONDS, "Done! +%d Diamonds." % Retention.FRIEND_DIAMONDS),
		"own": Loc.T("Itu kode kamu sendiri, hehe.", "That's your own code, hehe."),
		"used": Loc.T("Kamu udah pernah pakai kode teman.", "You already used a friend's code."),
		"invalid": Loc.T("Kodenya nggak valid, cek lagi ya.", "That code isn't valid, check it again."),
	}[r]
	if r == "ok":
		Meta.add_diamonds(Retention.FRIEND_DIAMONDS)
		Audio.play("levelup", -3.0)
	else:
		Audio.play("tick", -4.0)
	Meta.save_meta()
	status.text = Loc.main(msg)
	status.add_theme_color_override("font_color", Color("17643a") if r == "ok" else Color("b4372f"))
	return r
