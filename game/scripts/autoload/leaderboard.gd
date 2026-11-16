extends Node
## Online leaderboard on our own server (hostingrakyat.co.id/api/mahasigma/, the same PHP + SQLite API as
## Your Balls and Tiny Island; no Google Play Games). Player profile (nickname + flag), signed "Skor Sigma"
## submissions with an offline retry queue, and all-time / weekly / country boards.
## Ported from ../pinball/scripts/autoload/leaderboard.gd.

signal submitted(result: Dictionary)
signal profile_changed
## The server took a nickname or flag change; boards can reload.
signal profile_synced

const CONFIG_PATH := "res://config/online.json"
const NICK_PATTERN := "^[A-Za-z0-9 ._\\-]+$"
const GRADUATED := ["summa", "balance", "cumlaude", "tepat", "telat", "abadi"]
const MAX_SEMESTERS := 14
## Nobody graduates before semester 7, so the speed bonus tops out at 700 (max score 5700).
const FASTEST_GRADUATION := 7

var config: Dictionary = {}
var countries: Array = []
var last_result: Dictionary = {}
var busy := false
## Tests replace this with a Callable(method: String, url: String, body: String, done: Callable(code, reply)).
var transport := Callable()
var _codes := {}
var _flags: Texture2D
var _columns := 16
var _cell := Vector2(64, 48)
var _syncing := false
var _plugin: Object = null
var _waiting := {}
var _ticket := 0


func _ready() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
	config = d if d is Dictionary else {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/countries.json"))
	if data is Dictionary:
		countries = data.countries
		_columns = int(data.columns)
		_cell = Vector2(float(data.cell[0]), float(data.cell[1]))
		for i in countries.size():
			_codes[String(countries[i].code)] = i
		var pinned: Array = data.pinned
		countries.sort_custom(func(a: Dictionary, b: Dictionary):
			var pa := pinned.find(a.code)
			var pb := pinned.find(b.code)
			if pa >= 0 or pb >= 0:
				return pb < 0 or (pa >= 0 and pa < pb)
			return Loc.main(a) < Loc.main(b))
	if ResourceLoader.exists("res://assets/flags/flags_atlas.png"):
		_flags = load("res://assets/flags/flags_atlas.png")
	if Engine.has_singleton("MahasigmaServices"):
		_plugin = Engine.get_singleton("MahasigmaServices")
		_plugin.connect("service_event", _on_plugin_event)
	retry_pending.call_deferred()


func enabled() -> bool:
	return String(config.get("leaderboard_url", "")) != "" and String(config.get("signing_key", "")) != ""


## "Skor Sigma": GPA x1000, +1000 for graduating and +100 per semester left before the 14-semester limit.
## Only graduates get the speed bonus, so a fast drop-out never beats a real graduate.
static func sigma_score(ipk: float, sem: int, ending: String) -> int:
	var score := int(round(clampf(ipk, 0.0, 4.0) * 1000.0))
	if ending in GRADUATED:
		score += 1000 + maxi(0, MAX_SEMESTERS - maxi(sem, FASTEST_GRADUATION)) * 100
	return score


# --- Profile -----------------------------------------------------------------------------

func profile() -> Dictionary:
	var stored: Dictionary = Meta.settings.get("lb_profile", {})
	if not stored.has("install_id"):
		stored["install_id"] = Crypto.new().generate_random_bytes(16).hex_encode()
		Meta.settings["lb_profile"] = stored
		Meta.save_meta()
	return stored


func has_profile() -> bool:
	var p := profile()
	return nickname_problem(String(p.get("nickname", ""))) == "" and is_country(String(p.get("country", "")))


func default_country() -> String:
	var code := OS.get_locale().get_slice("_", 1).left(2).to_upper()
	return code if is_country(code) else "ID"


func set_profile(nickname: String, country: String) -> String:
	var clean := " ".join(nickname.strip_edges().split(" ", false))
	var problem := nickname_problem(clean)
	if problem != "":
		return problem
	if not is_country(country):
		return "bad_country"
	var p := profile()
	p["nickname"] = clean
	p["country"] = country
	Meta.settings["lb_profile"] = p
	Meta.settings["lb_profile_unsynced"] = true
	Meta.save_meta()
	profile_changed.emit()
	# A waiting score carries the new profile with it.
	if Meta.settings.has("lb_pending"):
		retry_pending()
	else:
		sync_profile()
	return ""


## The server keeps the flag per player, so a change must reach it now, not with the next score.
func sync_profile() -> void:
	if not bool(Meta.settings.get("lb_profile_unsynced", false)) or not has_profile() or _syncing or not enabled():
		return
	var p := profile()
	var ts := int(Time.get_unix_time_from_system())
	var row := {"install_id": p.install_id, "nickname": p.nickname, "country": p.country, "ts": ts,
		"sig": _hmac("|".join(["profile", p.install_id, p.nickname, p.country, str(ts)]))}
	_syncing = true
	_request("POST", "?action=profile", JSON.stringify(row), func(code: int, reply: Dictionary):
		_syncing = false
		if code == 0 or code == 429 or code >= 500:
			return
		Meta.settings.erase("lb_profile_unsynced")
		if _error(reply).begins_with("nickname_"):
			_drop_nickname()
		Meta.save_meta()
		profile_synced.emit())


## Local mirror of the server's shape rules; the server also filters profanity and contact details.
func nickname_problem(nick: String) -> String:
	if nick.length() < int(config.get("nickname_min", 3)) or nick.length() > int(config.get("nickname_max", 16)):
		return "nickname_length"
	if RegEx.create_from_string(NICK_PATTERN).search(nick) == null:
		return "nickname_characters"
	if RegEx.create_from_string("[A-Za-z]").search(nick) == null:
		return "nickname_letters"
	if RegEx.create_from_string("\\d{5,}").search(nick) != null:
		return "nickname_contact"
	return ""


func is_country(code: String) -> bool:
	return _codes.has(code)


func country_name(code: String) -> String:
	for entry: Dictionary in countries:
		if entry.code == code:
			return Loc.main(entry)
	return code


func flag(code: String) -> Texture2D:
	if _flags == null or not _codes.has(code):
		return null
	var index: int = _codes[code]
	var atlas := AtlasTexture.new()
	atlas.atlas = _flags
	atlas.region = Rect2(Vector2(index % _columns, index / _columns) * _cell, _cell)
	return atlas


func _drop_nickname() -> void:
	var stored := profile()
	stored.erase("nickname")
	Meta.settings["lb_profile"] = stored


# --- Scores ------------------------------------------------------------------------------

## Called on the ending screen. The best unsent run waits in meta.json until a profile exists / we are online.
func record_run(score: int, weeks: int, ending: String, graduated: bool) -> void:
	if score <= 0 or weeks < 1 or not enabled():
		return
	var pending: Dictionary = Meta.settings.get("lb_pending", {})
	if int(pending.get("score", 0)) < score:
		Meta.settings["lb_pending"] = {"score": score, "duration": weeks, "ball": ending, "odd": graduated}
		Meta.save_meta()
	retry_pending()


func has_pending() -> bool:
	return Meta.settings.has("lb_pending")


func retry_pending() -> void:
	var pending: Dictionary = Meta.settings.get("lb_pending", {})
	if pending.is_empty() or busy or not has_profile() or not enabled():
		return
	var p := profile()
	var row := {"install_id": p.install_id, "nickname": p.nickname, "country": p.country, "score": int(pending.score),
		"duration": int(pending.duration), "ball": String(pending.ball), "odd": bool(pending.odd),
		"version": String(ProjectSettings.get_setting("application/config/version", "")), "ts": int(Time.get_unix_time_from_system())}
	row["sig"] = signature(row)
	busy = true
	_request("POST", "?action=submit", JSON.stringify(row), func(code: int, reply: Dictionary):
		busy = false
		var accepted := code == 200 and bool(reply.get("ok", false))
		if _error(reply).begins_with("nickname_"):
			# Keep the run; the player picks another nickname and it is resent.
			_drop_nickname()
		elif accepted or (code >= 400 and code < 500 and code != 429):
			# Other rejections never succeed on retry, so drop them; network/rate problems retry later.
			Meta.settings.erase("lb_pending")
			if accepted:
				Meta.settings.erase("lb_profile_unsynced")
		Meta.save_meta()
		last_result = {"ok": accepted, "code": code, "error": "offline" if code == 0 else _error(reply),
			"data": reply.get("data", {}) if reply.get("data") is Dictionary else {}}
		submitted.emit(last_result))


func signature(row: Dictionary) -> String:
	return _hmac("|".join([row.install_id, row.nickname, row.country, str(row.score), str(row.duration), row.ball,
		"1" if row.odd else "0", row.version, str(row.ts)]))


func fetch_top(period: String, country: String, done: Callable) -> void:
	sync_profile()
	var query := "?action=top&period=%s&limit=%d&install_id=%s" % [period, int(config.get("top_limit", 50)), profile().install_id]
	if country != "":
		query += "&country=" + country
	_request("GET", query, "", func(code: int, reply: Dictionary):
		done.call(reply.get("data", {}) if code == 200 and bool(reply.get("ok", false)) and reply.get("data") is Dictionary else {}))


## The server sends "error": null on success; str(null) would not be "".
static func _error(reply: Dictionary) -> String:
	var e: Variant = reply.get("error")
	return e if e is String else ""


func _hmac(text: String) -> String:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, String(config.get("signing_key", "")).to_utf8_buffer(), text.to_utf8_buffer()).hex_encode()


# --- Transport: test hook, Android's own TLS stack (plugin), or Godot's HTTPRequest -----------

func _request(method: String, query: String, body: String, done: Callable) -> void:
	var url := String(config.get("leaderboard_url", "")) + query
	if transport.is_valid():
		transport.call(method, url, body, done)
		return
	# Editor / dev-shot runs never touch the real board unless asked (MS_LEADERBOARD=1); they look offline.
	if OS.has_feature("editor") and not OS.has_environment("MS_LEADERBOARD"):
		done.call(0, {})
		return
	if _plugin:
		_ticket += 1
		var tag := "lb%d" % _ticket
		_waiting[tag] = done
		_plugin.httpRequest(tag, method, url, body)
		return
	var http := HTTPRequest.new()
	http.timeout = float(config.get("timeout_seconds", 10))
	add_child(http)
	http.request_completed.connect(func(_result: int, code: int, _headers: PackedStringArray, raw: PackedByteArray):
		http.queue_free()
		_finish(done, code, raw.get_string_from_utf8()))
	var headers := PackedStringArray(["Content-Type: application/json", "User-Agent: Mahasigma/%s" % ProjectSettings.get_setting("application/config/version", "")])
	if http.request(url, headers, HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET, body) != OK:
		http.queue_free()
		done.call(0, {})


func _on_plugin_event(json: String) -> void:
	var d: Variant = JSON.parse_string(json)
	if not (d is Dictionary) or d.get("kind", "") != "http" or not _waiting.has(d.get("tag", "")):
		return
	var done: Callable = _waiting[d.tag]
	_waiting.erase(d.tag)
	_finish(done, int(d.get("code", 0)), String(d.get("body", "")))


func _finish(done: Callable, code: int, text: String) -> void:
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	done.call(code, parsed if parsed is Dictionary else {})
