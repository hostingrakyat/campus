extends Node
## Own-server leaderboard (autoload Leaderboard + popups). Run: godot --headless --path game res://tests/leaderboard_test.tscn
## Uses a fake transport, so nothing is sent to hostingrakyat.co.id. meta.json is backed up and restored.

var failures: Array[String] = []
var _meta_backup: Variant = null
var sent: Array = []
var reply_code := 200
var reply: Dictionary = {}


class FakeMain:
	extends Node
	var modals: Array = []

	func close_top_modal() -> void:
		if not modals.is_empty():
			modals.pop_back().queue_free()

	func open_modal(c: Control, _d: bool = true) -> Control:
		modals.append(c)
		add_child(c)
		return c

	func toast(_t: Variant, _c: Color = Color.WHITE, _d: float = 2.0) -> void:
		pass


func _ready() -> void:
	_meta_backup = FileAccess.get_file_as_string(Meta.PATH) if FileAccess.file_exists(Meta.PATH) else null
	Leaderboard.transport = _fake
	for k in ["lb_profile", "lb_pending", "lb_profile_unsynced"]:
		Meta.settings.erase(k)
	check_config()
	check_score()
	check_profile()
	check_submit()
	check_fetch()
	await check_popups()
	Leaderboard.transport = Callable()
	_restore()
	print("LEADERBOARD TEST: ", "PASS" if failures.is_empty() else "FAIL")
	for f: String in failures:
		print("FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)


func _fake(method: String, url: String, body: String, done: Callable) -> void:
	sent.append({"method": method, "url": url, "body": body})
	done.call(reply_code, reply)


func _restore() -> void:
	if _meta_backup == null:
		if FileAccess.file_exists(Meta.PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Meta.PATH))
	else:
		var f := FileAccess.open(Meta.PATH, FileAccess.WRITE)
		f.store_string(_meta_backup)
		f.close()
	Meta.load_meta()


func check_config() -> void:
	check(Leaderboard.enabled() and String(Leaderboard.config.leaderboard_url) == "https://hostingrakyat.co.id/api/mahasigma/", "online.json points at our own server")
	check(String(Leaderboard.config.signing_key).length() == 64, "the signing key is present")
	check(Leaderboard.countries.size() > 200 and Leaderboard.countries[0].code == "ID", "countries load with Indonesia first")
	check(Leaderboard.flag("ID") != null and Leaderboard.flag("ZZ") == null, "flags come from the atlas")
	check(not FileAccess.get_file_as_string("res://config/mobile_services.json").contains("leaderboards"), "no Play Games leaderboard config is left")


func check_score() -> void:
	check(Leaderboard.sigma_score(3.85, 8, "cumlaude") == 3850 + 1000 + 600, "graduate: GPA x1000 + 1000 + 100 per semester left")
	check(Leaderboard.sigma_score(4.0, 2, "do") == 4000, "a drop-out gets no graduation or speed bonus")
	check(Leaderboard.sigma_score(4.0, 2, "do") < Leaderboard.sigma_score(3.0, 12, "telat"), "any graduate beats a perfect-GPA drop-out")
	check(Leaderboard.sigma_score(5.0, 1, "summa") == 5700, "the best possible score is 5700, under the server's max of 6000")


func check_profile() -> void:
	for bad in ["ab", "12345", "Budi 081234567", "Bu!di", "x".repeat(17)]:
		check(Leaderboard.nickname_problem(bad) != "", "nickname refused: " + bad)
	for good in ["Budi Sigma", "Siti_07", "Rafi-2012"]:
		check(Leaderboard.nickname_problem(good) == "", "nickname allowed: " + good)
	check(Leaderboard.profile().install_id.length() == 32, "the install gets a 32-hex id")
	check(not Leaderboard.has_profile(), "no profile until a nickname and flag are chosen")
	check(Leaderboard.set_profile("Budi", "ZZ") == "bad_country", "unknown flag refused")
	sent.clear()
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"updated": true}}
	check(Leaderboard.set_profile("  Budi   Sigma ", "ID") == "" and Leaderboard.profile().nickname == "Budi Sigma", "nickname spaces are tidied")
	check(sent.size() == 1 and sent[0].url.ends_with("?action=profile"), "a profile change is synced at once")
	var row: Dictionary = JSON.parse_string(sent[0].body)
	var expect := Leaderboard._hmac("|".join(["profile", row.install_id, "Budi Sigma", "ID", str(int(row.ts))]))
	check(row.sig == expect, "the profile sync is signed")
	check(not Meta.settings.has("lb_profile_unsynced"), "a synced profile is no longer marked")


func check_submit() -> void:
	sent.clear()
	reply_code = 0
	reply = {}
	Leaderboard.record_run(5450, 96, "cumlaude", true)
	check(sent.size() == 1 and Leaderboard.has_pending(), "offline: the run is kept for later")
	var row: Dictionary = JSON.parse_string(sent[0].body)
	check(row.score == 5450 and row.duration == 96 and row.ball == "cumlaude" and row.odd == true, "the run carries score, weeks, ending and graduated")
	var typed := {"install_id": row.install_id, "nickname": row.nickname, "country": row.country, "score": int(row.score), "duration": int(row.duration),
		"ball": row.ball, "odd": row.odd, "version": row.version, "ts": int(row.ts)}
	check(row.sig == Leaderboard.signature(typed) and row.sig.length() == 64, "submissions are HMAC signed")
	sent.clear()
	Leaderboard.record_run(3000, 40, "do", false)
	check(int(Meta.settings.lb_pending.score) == 5450, "a lower run never replaces the waiting best")
	var got: Array = []
	var on_sub := func(r: Dictionary): got.append(r)
	Leaderboard.submitted.connect(on_sub)
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"all": {"rank": 3, "score": 5450}, "week": {"rank": 1, "score": 5450}, "country": {"rank": 2, "score": 5450}}}
	Leaderboard.retry_pending()
	check(not Leaderboard.has_pending() and got.size() == 1 and got[0].ok and got[0].data.all.rank == 3, "an accepted run clears the queue and reports the rank")
	reply_code = 422
	reply = {"ok": false, "error": "nickname_banned"}
	Leaderboard.record_run(4000, 50, "tepat", true)
	check(Leaderboard.has_pending() and not Leaderboard.has_profile(), "a refused nickname keeps the run and asks for a new name")
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"all": {"rank": 9, "score": 5450}}}
	Leaderboard.set_profile("Budi Baru", "ID")
	check(not Leaderboard.has_pending(), "the waiting run is resent with the new nickname")
	reply_code = 422
	reply = {"ok": false, "error": "implausible"}
	Leaderboard.record_run(5999, 1, "summa", true)
	check(not Leaderboard.has_pending(), "a run the server can never accept is dropped")
	Leaderboard.submitted.disconnect(on_sub)


func check_fetch() -> void:
	sent.clear()
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"period": "all", "rows": [{"rank": 1, "nickname": "Tari", "country": "ID", "score": 5800, "odd": true, "me": false}], "me": null}}
	var out: Array = []
	Leaderboard.fetch_top("week", "ID", func(d: Dictionary): out.append(d))
	check(sent.size() == 1 and sent[0].method == "GET" and sent[0].url.contains("period=week") and sent[0].url.contains("country=ID"), "board request carries period and country")
	check(out.size() == 1 and out[0].rows.size() == 1, "board rows come back")
	reply_code = 0
	Leaderboard.fetch_top("all", "", func(d: Dictionary): out.append(d))
	check(out[1].is_empty(), "offline boards come back empty")


func check_popups() -> void:
	var fake := FakeMain.new()
	add_child(fake)
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"period": "all", "rows": [
		{"rank": 1, "nickname": "Tari", "country": "ID", "score": 5800, "odd": true, "me": false},
		{"rank": 2, "nickname": "Budi Baru", "country": "ID", "score": 5450, "odd": true, "me": true}], "me": {"rank": 2, "score": 5450}}}
	var board := LeaderboardPopup.new(fake)
	fake.open_modal(board)
	await get_tree().process_frame
	check(board.rows.get_child_count() == 2 and board.mine.text.contains("#2"), "the board lists rows and the player's rank")
	board.select_tab(2)
	check(sent[-1].url.contains("country=ID"), "My Country tab asks for the player's flag")
	reply_code = 0
	board.reload()
	await get_tree().process_frame
	check(board.status.visible and board.rows.get_child_count() == 0, "offline shows a message instead of rows")
	var prof := ProfilePopup.new(fake)
	fake.open_modal(prof)
	prof.field.text = "ab"
	check(prof.save_profile() == "nickname_length" and prof.error.text != "", "the profile card shows nickname problems")
	reply_code = 200
	reply = {"ok": true, "error": null, "data": {"updated": true}}
	prof.field.text = "Siti Sigma"
	prof.country = "MY"
	check(prof.save_profile() == "" and Leaderboard.profile().country == "MY", "saving the card stores nickname and flag")
	var card := LeaderboardResult.new(fake, 5450)
	add_child(card)
	card.on_submitted({"ok": true, "code": 200, "data": {"all": {"rank": 4, "score": 5450}, "week": {"rank": 1, "score": 5450}, "country": {"rank": 1, "score": 5450}}})
	await get_tree().process_frame
	check(card.lines.get_child_count() >= 2, "the ending card shows world, weekly and country rank")
	card.on_submitted({"ok": false, "code": 0, "error": "offline"})
	await get_tree().process_frame
	check(card.lines.get_child_count() == 1, "the ending card says offline scores are sent later")
	card.queue_free()
	fake.queue_free()
	await get_tree().process_frame


func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
