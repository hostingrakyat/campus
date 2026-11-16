extends Node
## Player-retention + social services (owner rules 2026-11-16): FCM topics, local comeback reminders, server
## gifts (hostingrakyat.co.id/mahasigma/gifts.json), Google Play's rating popup and in-app updates, the share
## sheet and Play Games leaderboards. Talks to the MahasigmaServices Android plugin; on desktop it is a no-op.

signal update_ready
signal gift_received(diamonds: int, title: Dictionary)

## Must equal version/code in export_presets.cfg (tests/services_test checks it): the push version topic.
const VERSION_CODE := 12
const CONFIG_PATH := "res://config/mobile_services.json"
const ROOT_CERT := "res://config/isrg_root_x1.pem"
const MAX_GIFT_DIAMONDS := 100
## Local reminders after the player leaves: id, delay, title, body.
const REMINDERS := [
	[1, 86400, {"id": "Kampus nungguin kamu!", "en": "Campus is waiting for you!"}, {"id": "Rencana minggu ini belum dijalanin. Hadiah harianmu juga udah siap.", "en": "This week's plan isn't done yet. Your daily reward is ready too."}],
	[2, 259200, {"id": "Dosen PA nanyain kabarmu...", "en": "Your advisor is asking about you..."}, {"id": "Udah 3 hari nggak ke kampus. Balik yuk, ada hadiah comeback!", "en": "3 days away from campus. Come back, there's a comeback gift!"}],
	[3, 604800, {"id": "Kangen nih :(", "en": "We miss you :("}, {"id": "Teman-teman sekelas udah mau UAS. Kamu gimana?", "en": "Your classmates are about to sit finals. How about you?"}],
]

var config: Dictionary = {}
var push_started := false
var _plugin: Object = null
var _lang_topic := ""


func _ready() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
	config = d if d is Dictionary else {}
	if Engine.has_singleton("MahasigmaServices"):
		_plugin = Engine.get_singleton("MahasigmaServices")
		_plugin.connect("service_event", _on_event)
	Loc.mode_changed.connect(_on_lang_changed)
	cancel_reminders()
	print("[Services] config=%s plugin=%s" % [not config.is_empty(), _plugin != null])


func available() -> bool:
	return _plugin != null


func prefix() -> String:
	return String(config.get("push_prefix", "ms"))


## Topics this install listens to: everyone, its language and its build (for "update available" pushes).
func topics() -> PackedStringArray:
	return PackedStringArray(["%s_all" % prefix(), "%s_lang_%s" % [prefix(), Loc.main_lang()], "%s_v%d" % [prefix(), VERSION_CODE]])


## Subscribes to FCM topics. Called after the first week starts (not at launch), so the permission prompt
## comes once the player knows the game.
func start_push() -> void:
	if push_started or not bool(config.get("push_enabled", false)):
		return
	push_started = true
	_lang_topic = topics()[1]
	if _plugin:
		_plugin.startPush(",".join(topics()))
		var last := int(Meta.settings.get("push_version", 0))
		if last > 0 and last != VERSION_CODE:
			_plugin.stopTopic("%s_v%d" % [prefix(), last])
	Meta.settings["push_version"] = VERSION_CODE
	Meta.save_meta()


func _on_lang_changed() -> void:
	if not push_started or _plugin == null:
		return
	var now := topics()[1]
	if now != _lang_topic:
		_plugin.stopTopic(_lang_topic)
		_plugin.startPush(now)
		_lang_topic = now


# --- Comeback reminders --------------------------------------------------------------------

func schedule_reminders() -> void:
	if _plugin == null:
		return
	for r in REMINDERS:
		_plugin.scheduleNotification(r[0], r[1], Loc.main(r[2]), Loc.main(r[3]))


func cancel_reminders() -> void:
	if _plugin == null:
		return
	for r in REMINDERS:
		_plugin.cancelNotification(r[0])


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			Meta.settings["last_seen"] = int(Time.get_unix_time_from_system())
			Meta.save_meta()
			schedule_reminders()
		NOTIFICATION_APPLICATION_RESUMED:
			cancel_reminders()


# --- Server gifts ------------------------------------------------------------------------------

## Fetches gifts.json; every gift id is claimed once per install and only before its "until" date.
func fetch_gifts() -> void:
	var url := String(config.get("gifts_url", ""))
	if url == "" or OS.has_feature("editor") and not OS.has_environment("MS_FETCH_GIFTS"):
		return
	if _plugin:
		_plugin.fetchText(url)
	else:
		_fetch(url, false)


## Some Android CA stores reject the site's newer Let's Encrypt chain; on a TLS failure the request is
## retried trusting only the bundled ISRG Root X1 (public certificate, config/isrg_root_x1.pem).
func _fetch(url: String, pinned: bool) -> void:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	if pinned:
		var cert := X509Certificate.new()
		if cert.load(ROOT_CERT) != OK:
			http.queue_free()
			return
		http.set_tls_options(TLSOptions.client(cert))
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		print("[Services] gifts fetch result=%d code=%d pinned=%s" % [result, code, pinned])
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			claim_gifts(body.get_string_from_utf8(), Time.get_date_string_from_system())
		elif result == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR and not pinned:
			_fetch(url, true))
	if http.request(url) != OK:
		http.queue_free()


## Pure: applies the gifts in a gifts.json text. Returns the diamonds granted.
func claim_gifts(text: String, today: String) -> int:
	var d: Variant = JSON.parse_string(text)
	if not (d is Dictionary) or not (d.get("gifts") is Array):
		return 0
	var claimed: Array = Meta.settings.get("gifts_claimed", [])
	var total := 0
	for g in d.gifts:
		if not (g is Dictionary):
			continue
		var id := String(g.get("id", ""))
		var until := String(g.get("until", "9999-12-31"))
		var dia := clampi(int(g.get("diamonds", 0)), 0, MAX_GIFT_DIAMONDS)
		if id == "" or id in claimed or until < today or dia <= 0:
			continue
		claimed.append(id)
		Meta.add_diamonds(dia)
		total += dia
		var title: Dictionary = g.get("title", {}) if g.get("title") is Dictionary else {}
		gift_received.emit(dia, title)
	Meta.settings["gifts_claimed"] = claimed
	Meta.save_meta()
	print("[Services] gifts checked, +%d Diamond" % total)
	return total


# --- Rating popup ----------------------------------------------------------------------------

## Asks for Google Play's rating sheet after a happy moment, at most once every 45 days (Play has its own quota).
func ask_review(happy: bool) -> bool:
	if not happy:
		return false
	var now := int(Time.get_unix_time_from_system())
	if now - int(Meta.settings.get("review_asked", 0)) < 45 * 86400:
		return false
	Meta.settings["review_asked"] = now
	Meta.save_meta()
	if _plugin:
		_plugin.requestReview()
	return true


# --- In-app updates ----------------------------------------------------------------------------

func check_update() -> void:
	if _plugin:
		_plugin.checkUpdate(false)


func complete_update() -> void:
	if _plugin:
		_plugin.completeUpdate()


# --- Share & leaderboards ------------------------------------------------------------------

func store_url() -> String:
	return String(config.get("store_url", "https://play.google.com/store/apps/details?id=com.hostingrakyat.mahasigma"))


## Saves the current screen as a PNG and opens the share sheet with the text (desktop: saves only).
func share_screen(text: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "user://share_mahasigma.png"
	img.save_png(path)
	if _plugin:
		_plugin.shareImage(ProjectSettings.globalize_path(path), text)


func share_text(text: String) -> void:
	if _plugin:
		_plugin.shareImage("", text)
	else:
		DisplayServer.clipboard_set(text)


func leaderboard_id(key: String) -> String:
	var boards: Variant = config.get("leaderboards", {})
	return String(boards.get(key, "")) if boards is Dictionary else ""


func has_leaderboards() -> bool:
	return _plugin != null and _plugin.hasLeaderboards() and leaderboard_id("ipk") != ""


func submit_score(key: String, value: int) -> void:
	if has_leaderboards() and leaderboard_id(key) != "":
		_plugin.submitScore(leaderboard_id(key), value)


func show_leaderboard(key: String = "") -> void:
	if has_leaderboards():
		_plugin.showLeaderboard(leaderboard_id(key) if key != "" else "")


func _on_event(json: String) -> void:
	var d: Variant = JSON.parse_string(json)
	if not (d is Dictionary):
		return
	if d.get("kind", "") == "update_ready":
		update_ready.emit()
	elif d.get("kind", "") == "fetched" and String(d.get("url", "")) == String(config.get("gifts_url", "")):
		print("[Services] gifts fetch code=%s" % d.get("code", 0))
		if int(d.get("code", 0)) == 200:
			claim_gifts(String(d.get("body", "")), Time.get_date_string_from_system())
	elif d.get("kind", "") == "push":
		print("[Services] push topic=%s ok=%s" % [d.get("topic", ""), d.get("ok", false)])
