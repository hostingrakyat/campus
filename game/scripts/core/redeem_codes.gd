class_name RedeemCodes
extends RefCounted
## Booth gift codes (ITK expo 2026, spec: hostingrakyat-v2/booth/CODE_SPEC.md). Every visitor gets a
## random XXXXX-XXXXX-XXXXX code that also works in Magic Auction, Your Balls and My Balls. The game
## checks only its 3-character game tag (chars 8..10), offline: HMAC-SHA256(BoothKey.GAME_KEY,
## "ITK26:" + body). The server tag (chars 11..14) is ignored. Each code works once per save; used
## codes are kept in Meta.redeemed. A valid code unlocks the ITK limited outfit (cosmetic only).

const ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const CODE_LENGTH := 15
const BODY_LENGTH := 8
const GAME_TAG_LENGTH := 3
const PREFIX := "ITK26:"

const OK := "ok"
const INVALID := "invalid"
const USED := "used"
const SAVE_FAILED := "save_failed"


## Upper case, letters and digits only; returns "" unless exactly 15 characters from ALPHABET.
static func normalise(code: String) -> String:
	var raw := ""
	for ch: String in code.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			raw += ch
	if raw.length() != CODE_LENGTH:
		return ""
	for ch: String in raw:
		if not ALPHABET.contains(ch):
			return ""
	return raw


## tag(key, text, n): HMAC-SHA256 over "ITK26:" + text, first n bytes mapped onto ALPHABET.
## The key is the hex string itself as UTF-8 bytes (not hex-decoded).
static func tag(key: String, text: String, n: int) -> String:
	var digest := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), (PREFIX + text).to_utf8_buffer())
	var out := ""
	for i: int in n:
		out += ALPHABET[digest[i] % ALPHABET.length()]
	return out


## True when the code's game tag matches. An empty key means the embedded booth key.
static func game_ok(code: String, key: String = "") -> bool:
	var raw := normalise(code)
	if raw.is_empty():
		return false
	var game_key := key if not key.is_empty() else BoothKey.GAME_KEY
	return raw.substr(BODY_LENGTH, GAME_TAG_LENGTH) == tag(game_key, raw.substr(0, BODY_LENGTH), GAME_TAG_LENGTH)


## Claims a code: OK, INVALID, USED or SAVE_FAILED. On OK the ITK outfit is owned (and worn when a run
## is active).
static func claim(code: String, key: String = "") -> String:
	var raw := normalise(code)
	if raw.is_empty() or not game_ok(raw, key):
		return INVALID
	if Meta.redeemed.has(raw):
		return USED
	var had_item: bool = Meta.owned.get(Data.ITK_LIMITED_ITEM, false)
	Meta.redeemed.append(raw)
	Meta.owned[Data.ITK_LIMITED_ITEM] = true
	if not Meta.save_meta():
		Meta.redeemed.erase(raw)
		if not had_item:
			Meta.owned.erase(Data.ITK_LIMITED_ITEM)
		return SAVE_FAILED
	if not Game.s.is_empty():
		Game.equip(Data.ITK_LIMITED_ITEM)
	return OK


## Player-facing text for a claim result. `worn`: the outfit was put on right away (a run is active).
static func message(result: String, worn: bool = false) -> Dictionary:
	match result:
		OK:
			if worn:
				return Loc.T("Berhasil! Seragam PDH ITK (Limited) udah masuk Lemari dan langsung kamu pakai.", "Done! The ITK PDH Uniform (Limited) is in your Wardrobe and you're wearing it.")
			return Loc.T("Berhasil! Seragam PDH ITK (Limited) udah masuk Lemari. Pilih pas bikin karakter atau di Lemari.", "Done! The ITK PDH Uniform (Limited) is in your Wardrobe. Pick it when you create a character or in the Wardrobe.")
		USED:
			return Loc.T("Kode ini sudah dipakai di save ini.", "This code has already been used on this save.")
		SAVE_FAILED:
			return Loc.T("Gagal nyimpen. Coba lagi, ya.", "Couldn't save. Please try again.")
	return Loc.T("Kodenya nggak cocok. Cek lagi huruf dan angkanya, ya.", "That code doesn't match. Check the letters and numbers and try again.")
