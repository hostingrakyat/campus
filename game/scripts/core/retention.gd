class_name Retention
extends RefCounted
## Comeback hooks (owner rule "comeback-first"): a 7-day daily reward streak, a comeback gift after days away,
## and friend invite codes. Pure functions over a settings dictionary so they are easy to test.

## Diamonds for day 1..7 of the streak; day 8 starts again at day 1.
const STREAK := [1, 1, 2, 2, 3, 3, 8]
const COMEBACK_DAYS := 3
const COMEBACK_DIAMONDS := 10
const FRIEND_DIAMONDS := 20
const INVITER_DIAMONDS := 10
const CODE_CHARS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"


static func _day_index(date: String) -> int:
	var parts := date.split("-")
	if parts.size() != 3:
		return 0
	var unix := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]), "hour": 12})
	return int(unix / 86400)


## What today's claim would give: {"can": bool, "day": 1..7, "diamonds": int, "comeback": int}.
static func daily_preview(st: Dictionary, today: String) -> Dictionary:
	var last := String(st.get("daily_last", ""))
	if last == today:
		return {"can": false, "day": int(st.get("daily_streak", 1)), "diamonds": 0, "comeback": 0}
	var gap := _day_index(today) - _day_index(last) if last != "" else 999
	var streak := int(st.get("daily_streak", 0))
	var day := (streak % STREAK.size()) + 1 if gap == 1 else 1
	var comeback := COMEBACK_DIAMONDS if last != "" and gap >= COMEBACK_DAYS else 0
	return {"can": true, "day": day, "diamonds": STREAK[day - 1], "comeback": comeback}


## Claims today's reward into st (mutates the settings dict). Returns the preview that was applied.
static func daily_claim(st: Dictionary, today: String) -> Dictionary:
	var p := daily_preview(st, today)
	if not p.can:
		return p
	st["daily_last"] = today
	st["daily_streak"] = p.day
	return p


# --- Invite codes ----------------------------------------------------------------------------------

## 6-letter personal code + 1 check letter, derived from a seed (the device id).
static func invite_code(seed: String) -> String:
	var h := absi(hash("mahasigma:" + seed))
	var body := ""
	for i in 6:
		body += CODE_CHARS[h % CODE_CHARS.length()]
		h = int(h / CODE_CHARS.length()) + i * 7919
	return body + _check(body)


static func _check(body: String) -> String:
	var sum := 0
	for i in body.length():
		sum += (i + 3) * CODE_CHARS.find(body[i])
	return CODE_CHARS[sum % CODE_CHARS.length()]


static func normalize(code: String) -> String:
	return code.strip_edges().to_upper().replace(" ", "").replace("-", "")


static func valid_code(code: String) -> bool:
	var c := normalize(code)
	if c.length() != 7:
		return false
	for ch in c:
		if CODE_CHARS.find(ch) < 0:
			return false
	return _check(c.substr(0, 6)) == c[6]


## Redeems a friend's code once per install: "ok", "own", "used", "invalid".
static func redeem_friend(st: Dictionary, code: String, own_code: String) -> String:
	var c := normalize(code)
	if not valid_code(c):
		return "invalid"
	if c == normalize(own_code):
		return "own"
	if String(st.get("friend_code", "")) != "":
		return "used"
	st["friend_code"] = c
	return "ok"
