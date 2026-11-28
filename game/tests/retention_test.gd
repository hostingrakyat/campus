extends Node
## 0.6.0 retention + social + tutorial features. Run: godot --headless --path game res://tests/retention_test.tscn
## The player's meta.json is backed up first and restored afterwards.

var failures: Array[String] = []
var _meta_backup: Variant = null


class FakeMain:
	extends Node
	var calls: Array[String] = []
	var toasts: Array = []

	func close_top_modal() -> void:
		calls.append("close")

	func open_modal(c: Control, _d: bool = true) -> Control:
		calls.append("modal")
		return c

	func toast(t: Variant, _c: Color = Color.WHITE, _d: float = 2.0) -> void:
		toasts.append(t)

	func goto(name: String, _a: Dictionary = {}) -> void:
		calls.append("goto:" + name)


func _ready() -> void:
	_meta_backup = FileAccess.get_file_as_string(Meta.PATH) if FileAccess.file_exists(Meta.PATH) else null
	check_versions()
	check_daily()
	check_invite()
	check_gifts()
	check_review_and_topics()
	await check_tutorial()
	await check_popups()
	_restore()
	print("RETENTION TEST: ", "PASS" if failures.is_empty() else "FAIL")
	for f: String in failures:
		print("FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)


func _restore() -> void:
	if _meta_backup == null:
		if FileAccess.file_exists(Meta.PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Meta.PATH))
	else:
		var f := FileAccess.open(Meta.PATH, FileAccess.WRITE)
		f.store_string(_meta_backup)
		f.close()
	Meta.load_meta()


## Mandatory release rule: version name/code identical everywhere the code keeps them.
func check_versions() -> void:
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var codes := RegEx.create_from_string("version/code=(\\d+)").search_all(presets)
	var names := RegEx.create_from_string("version/name=\"([^\"]+)\"").search_all(presets)
	check(codes.size() == 2 and codes.all(func(m): return int(m.get_string(1)) == Services.VERSION_CODE), "every export preset has version code %d" % Services.VERSION_CODE)
	var filters := RegEx.create_from_string("
include_filter=\"([^\"]*)\"").search_all(presets)
	check(filters.size() == 3 and filters.all(func(m): return m.get_string(1).contains("config/*.json") and m.get_string(1).contains("config/*.pem")), "exports include config/*.json and config/*.pem (services config, root cert)")
	check(not Services.config.is_empty() and bool(Services.config.get("push_enabled", false)), "services config loads and push is on")
	var ver := String(ProjectSettings.get_setting("application/config/version", ""))
	check(names.size() == 2 and names.all(func(m): return m.get_string(1) == ver), "export presets carry version name %s" % ver)
	# iOS preset: build number = version code, short version = version name.
	var ios_code := RegEx.create_from_string("application/version=\"(\\d+)\"").search(presets)
	var ios_name := RegEx.create_from_string("application/short_version=\"([^\"]+)\"").search(presets)
	check(ios_code != null and int(ios_code.get_string(1)) == Services.VERSION_CODE, "iOS preset build number is %d" % Services.VERSION_CODE)
	check(ios_name != null and ios_name.get_string(1) == ver, "iOS preset short version is %s" % ver)


func check_daily() -> void:
	var st := {}
	var p := Retention.daily_preview(st, "2026-11-16")
	check(p.can and p.day == 1 and p.diamonds == Retention.STREAK[0] and p.comeback == 0, "first ever claim is day 1 without comeback bonus")
	Retention.daily_claim(st, "2026-11-16")
	check(not Retention.daily_preview(st, "2026-11-16").can, "only one claim per day")
	var days := ["2026-11-17", "2026-11-18", "2026-11-19", "2026-11-20", "2026-11-21", "2026-11-22"]
	for d in days:
		Retention.daily_claim(st, d)
	check(int(st.daily_streak) == 7, "seven days in a row reach day 7")
	var wrap := Retention.daily_preview(st, "2026-11-23")
	check(wrap.day == 1, "day 8 starts the streak again")
	var miss := Retention.daily_preview(st, "2026-11-24")
	check(miss.day == 1 and miss.comeback == 0, "missing one day resets the streak, no comeback yet")
	var back := Retention.daily_preview(st, "2026-11-26")
	check(back.comeback == Retention.COMEBACK_DIAMONDS, "after %d days away the comeback gift appears" % Retention.COMEBACK_DAYS)
	check(Retention.daily_preview({"daily_last": "2026-12-31", "daily_streak": 3}, "2027-01-01").day == 4, "the streak continues across a year boundary")


func check_invite() -> void:
	var mine := Retention.invite_code("device-a")
	var friend := Retention.invite_code("device-b")
	check(mine.length() == 7 and Retention.valid_code(mine) and Retention.valid_code(friend), "invite codes are 7 characters and self-checking")
	check(mine != friend, "different devices get different codes")
	check(Retention.invite_code("device-a") == mine, "a device always gets the same code")
	var bad := mine.substr(0, 6) + ("A" if mine[6] != "A" else "B")
	check(not Retention.valid_code(bad), "a mistyped check letter is rejected")
	var st := {}
	check(Retention.redeem_friend(st, mine, mine) == "own", "your own code does not work")
	check(Retention.redeem_friend(st, friend.to_lower(), mine) == "ok", "a friend's code works (any case)")
	check(Retention.redeem_friend(st, Retention.invite_code("device-c"), mine) == "used", "only one friend code per install")
	check(Retention.redeem_friend({}, "XXXXXXX", mine) == "invalid", "random text is invalid")


func check_gifts() -> void:
	Meta.settings.erase("gifts_claimed")
	var d0 := Meta.diamonds
	var text := JSON.stringify({"gifts": [
		{"id": "sorry_0601", "diamonds": 15, "until": "2026-12-31", "title": {"id": "Maaf ya", "en": "Sorry"}},
		{"id": "old", "diamonds": 50, "until": "2026-01-01"},
		{"id": "huge", "diamonds": 99999, "until": "2026-12-31"},
	]})
	var got := Services.claim_gifts(text, "2026-11-16")
	check(got == 15 + Services.MAX_GIFT_DIAMONDS and Meta.diamonds == d0 + got, "valid gifts are granted, expired skipped, huge capped")
	check(Services.claim_gifts(text, "2026-11-16") == 0, "a gift id is claimed only once")
	check(Services.claim_gifts("not json", "2026-11-16") == 0 and Services.claim_gifts("{}", "2026-11-16") == 0, "broken gifts.json is ignored")


func check_review_and_topics() -> void:
	Meta.settings.erase("review_asked")
	check(not Services.ask_review(false), "no rating popup after a sad moment")
	check(Services.ask_review(true), "rating popup after a happy moment")
	check(not Services.ask_review(true), "rating popup is throttled")
	var t := Services.topics()
	check(t.size() == 3 and t[0] == "ms_all" and t[1].begins_with("ms_lang_") and t[2] == "ms_v%d" % Services.VERSION_CODE, "push topics: all, language and version")


func check_tutorial() -> void:
	Tutorial.disabled = false
	Game.s = {}
	Tutorial.restart()
	var expect_first := 1 if Game.has_run() else 0
	check(Tutorial.step == expect_first, "tutorial starts at the first step that fits")
	Tutorial.step = 0
	Tutorial.on_screen("title")
	await get_tree().process_frame
	check(Tutorial._bubble.visible, "the hint bubble shows on its screen")
	Tutorial.on_screen("create")
	check(not Tutorial._bubble.visible, "the bubble hides on other screens")
	var btn := Button.new()
	btn.size = Vector2(300, 80)
	add_child(btn)
	Tutorial.mark("start_btn", btn)
	Tutorial.on_screen("title")
	await get_tree().process_frame
	check(Tutorial._ring.visible and Tutorial._arrow.visible, "pointer and ring mark the real control")
	check(Tutorial._ring.mouse_filter == Control.MOUSE_FILTER_IGNORE and Tutorial._arrow.mouse_filter == Control.MOUSE_FILTER_IGNORE, "taps pass through the overlay")
	Tutorial.notify("activity_picked")
	check(Tutorial.current_id() == "start", "a different action does not advance the step")
	var order := ["new_run", "slot_opened", "activity_picked", "week_started", "minigame_done", "explore_opened", "explore_moved"]
	for e in order:
		Tutorial.notify(e)
	check(Tutorial.current_id() == "done", "each real action advances exactly one step")
	Tutorial.notify("explore_closed")
	check(not Tutorial.active() and Tutorial.is_done(), "the last action finishes the tutorial")
	Tutorial.begin_if_needed()
	check(not Tutorial.active(), "a finished tutorial does not start again")
	Tutorial.restart()
	check(Tutorial.active(), "Settings > Replay starts it again")
	Tutorial.skip()
	check(not Tutorial.active() and Tutorial.is_done(), "Skip ends it and remembers")
	Tutorial.step = 4
	Tutorial.notify("week_done")
	check(Tutorial.current_id() == "explore", "a week without a mini-game still moves the tutorial on")
	Tutorial.skip()
	btn.queue_free()
	Tutorial.on_screen("")


func check_popups() -> void:
	var fake := FakeMain.new()
	add_child(fake)
	Meta.settings.erase("lang_chosen")
	var lang := LanguagePopup.new(fake)
	add_child(lang)
	lang.pick(Loc.Mode.DUAL_EN)
	check(Loc.main_lang() == "en" and Meta.settings.get("lang_chosen", false), "first-launch choice sets English")
	lang.pick(Loc.Mode.DUAL_ID)
	check(Loc.main_lang() == "id", "first-launch choice sets Indonesian")
	lang.queue_free()
	Meta.settings.erase("daily_last")
	Meta.settings.erase("daily_streak")
	var d0 := Meta.diamonds
	var daily := DailyRewardPopup.new(fake)
	add_child(daily)
	daily.claim()
	check(Meta.diamonds == d0 + Retention.STREAK[0] and not DailyRewardPopup.should_open(), "claiming the daily reward pays once per day")
	daily.queue_free()
	Meta.settings.erase("friend_code")
	Meta.settings.erase("invite_rewarded")
	var inv := InvitePopup.new(fake)
	add_child(inv)
	var d1 := Meta.diamonds
	inv.share_code()
	inv.share_code()
	check(Meta.diamonds == d1 + Retention.INVITER_DIAMONDS, "sharing your code pays the inviter once")
	inv.field.text = Retention.invite_code("someone-else")
	check(inv.redeem() == "ok" and Meta.diamonds == d1 + Retention.INVITER_DIAMONDS + Retention.FRIEND_DIAMONDS, "a friend's code pays the new player")
	inv.field.text = InvitePopup.my_code()
	check(inv.redeem() == "own", "your own code is refused in the popup")
	inv.queue_free()
	fake.queue_free()
	await get_tree().process_frame


func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
