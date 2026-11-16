extends Node
## ITK limited outfit + booth gift codes (hostingrakyat-v2/booth/CODE_SPEC.md).
## Run: godot --headless --path game res://tests/redeem_test.tscn
## Vectors use the throwaway GAMEKEY_TEST key. The player's meta.json is restored afterwards.

const TEST_KEY := "GAMEKEY_TEST"
const VALID: Array[String] = ["ABCDE-FGH3S-MZN63", "23456-789WY-VCGTA", "ZZZZZ-ZZZVT-GZ5FW", "KMNPQ-RSTPD-W6XZB"]
const ITEM := "top_itk_pdh"

var failures: Array[String] = []
var _backup: Variant = null
var _run_backup: Variant = null


func _ready() -> void:
	_backup_meta()
	check_item()
	check_format()
	check_vectors()
	check_claims()
	check_in_run()
	await check_popup()
	await check_character()
	_restore_meta()
	print("REDEEM TEST: ", "PASS" if failures.is_empty() else "FAIL")
	for f: String in failures:
		print("FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)


func reset() -> void:
	Meta.owned.erase(ITEM)
	Meta.redeemed.clear()
	Game.s = {}


func check_item() -> void:
	reset()
	var it: Dictionary = Data.ITEMS.get(ITEM, {})
	check(Data.ITK_LIMITED_ITEM == ITEM and not it.is_empty(), "the ITK limited outfit exists")
	check(it.get("slot", "") == "top" and it.get("limited", false), "it is a limited top")
	check(not it.has("price_c") and not it.has("price_d"), "it has no price")
	check(Loc.main(it.name).contains("Limited") and String(it.name.en).contains("Limited"), "its name says Limited in both languages")
	check(not Meta.owns(ITEM), "nobody owns it by default")
	check(not Data.DEFAULT_LOOK.values().has(ITEM), "it is not part of the default look")
	for npc in Data.NPC_LOOKS:
		check(Data.NPC_LOOKS[npc].get("top", "") != ITEM, "no NPC wears it")
	Game.new_run("Tes", "IF", Data.DEFAULT_LOOK)
	Game.s.coins = 999999
	Meta.diamonds = 999999
	var r: Dictionary = Game.buy_item(ITEM)
	check(not r.ok and not Meta.owns(ITEM), "it cannot be bought with coins or diamonds")
	Game.equip(ITEM)
	check(Game.s.look.top != ITEM, "it cannot be worn before it is unlocked")
	reset()
	check(load("res://assets/itk/itk_emblem.png") is Texture2D and load("res://assets/itk/name_tag.png") is Texture2D, "ITK emblem and name tag textures load")


func check_format() -> void:
	check(RedeemCodes.normalise(" abcde fgh3s-mzn63 ") == "ABCDEFGH3SMZN63", "lowercase, spaces and dashes are normalised")
	check(RedeemCodes.normalise("ABCDE-FGH3S-MZN6") == "", "a 14-character code is rejected")
	check(RedeemCodes.normalise("ABCDE-FGH3S-MZN633") == "", "a 16-character code is rejected")
	check(RedeemCodes.normalise("ABCDE-FGH3S-MZN60") == "" and RedeemCodes.normalise("ABCDE-FGH3S-MZNO3") == "", "characters outside the alphabet (0, O) are rejected")
	check(RedeemCodes.normalise("") == "", "an empty code is rejected")
	check(BoothKey.GAME_KEY.length() == 64 and BoothKey.GAME_KEY.is_valid_hex_number(), "the embedded booth key is a 64-character hex string")


func check_vectors() -> void:
	for code: String in VALID:
		check(RedeemCodes.game_ok(code, TEST_KEY), "test vector %s is valid" % code)
		check(RedeemCodes.game_ok(code.to_lower().replace("-", " "), TEST_KEY), "test vector %s is valid in lower case with spaces" % code)
	check(RedeemCodes.tag(TEST_KEY, "ABCDEFGH", 3) == "3SM", "tag() matches the reference implementation")
	check(not RedeemCodes.game_ok("ABCDE-FGH3T-MZN63", TEST_KEY), "a wrong game tag is rejected")
	check(not RedeemCodes.game_ok("ABCDE-FGH3S-MZN63"), "test codes do not work with the real key")
	check(RedeemCodes.game_ok("ABCDE-FGH3S-MAAAA", TEST_KEY), "the server tag is ignored by the game")


func check_claims() -> void:
	reset()
	check(RedeemCodes.claim("WRONG-CODE", TEST_KEY) == RedeemCodes.INVALID and not Meta.owns(ITEM), "a wrong-length code grants nothing")
	check(RedeemCodes.claim("ABCDE-FGH3T-MZN63", TEST_KEY) == RedeemCodes.INVALID and not Meta.owns(ITEM), "a wrong tag grants nothing")
	check(RedeemCodes.claim("ABCDE-FGH3S-MZN63") == RedeemCodes.INVALID, "a test-key code grants nothing with the real key")
	check(RedeemCodes.claim("abcde fgh3s mzn63", TEST_KEY) == RedeemCodes.OK and Meta.owns(ITEM), "a valid booth code (lowercase, spaces) unlocks the outfit")
	check(Meta.redeemed.has("ABCDEFGH3SMZN63"), "the used code is remembered in the save")
	check(RedeemCodes.claim("ABCDE-FGH3S-MZN63", TEST_KEY) == RedeemCodes.USED, "the same code works once per save")
	check(RedeemCodes.claim("abcdefgh3smzn63", TEST_KEY) == RedeemCodes.USED, "reuse is caught in any spelling")
	Meta.redeemed.clear()
	Meta.owned.erase(ITEM)
	Meta.load_meta()
	check(Meta.redeemed.has("ABCDEFGH3SMZN63") and Meta.owns(ITEM), "used codes and the outfit survive a reload")
	check(RedeemCodes.claim("23456-789WY-VCGTA", TEST_KEY) == RedeemCodes.OK, "a different valid code still works")
	for r in [RedeemCodes.OK, RedeemCodes.USED, RedeemCodes.INVALID, RedeemCodes.SAVE_FAILED]:
		var m: Dictionary = RedeemCodes.message(r)
		check(m.get("id", "") != "" and m.get("en", "") != "", "message %s exists in ID and EN" % r)


func check_in_run() -> void:
	reset()
	Game.new_run("Tes", "IF", Data.DEFAULT_LOOK)
	check(RedeemCodes.claim("ZZZZZ-ZZZVT-GZ5FW", TEST_KEY) == RedeemCodes.OK, "a code claimed during a run works")
	check(Game.s.look.top == ITEM, "the outfit is worn right away during a run")
	reset()


func check_popup() -> void:
	reset()
	var main := Node.new()
	add_child(main)
	var popup := RedeemPopup.new(main)
	add_child(popup)
	await get_tree().process_frame
	var body := "HJKMNPQR"
	var code := body + RedeemCodes.tag(BoothKey.GAME_KEY, body, 3) + "ABCD"
	popup.field.text = code.to_lower().insert(5, "-")
	popup.claim()
	check(popup.last_result == RedeemCodes.OK and Meta.owns(ITEM), "Gift Code popup claims a real booth code")
	check(popup.status.text == Loc.main(RedeemCodes.message(RedeemCodes.OK)), "the popup says the gift is in the Wardrobe")
	popup.field.text = code
	popup.claim()
	check(popup.last_result == RedeemCodes.USED and popup.status.text == Loc.main(RedeemCodes.message(RedeemCodes.USED)), "the popup says a reused code is already used")
	popup.field.text = "NOPE"
	popup.claim()
	check(popup.last_result == RedeemCodes.INVALID, "the popup rejects a wrong code")
	popup.queue_free()
	main.queue_free()
	await get_tree().process_frame
	reset()


func check_character() -> void:
	var c := VinylChar.new()
	add_child(c)
	var look := Data.DEFAULT_LOOK.duplicate()
	look.top = ITEM
	c.build(look, "IF")
	var decals := 0
	for n in c.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).mesh is QuadMesh:
			decals += 1
	check(decals == 2, "the uniform shows the ITK emblem and the name tag (got %d)" % decals)
	look.top = "top_tee"
	c.build(look, "IF")
	await get_tree().process_frame
	decals = 0
	for n in c.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).mesh is QuadMesh:
			decals += 1
	check(decals == 0, "other tops have no ITK decals")
	c.queue_free()


func _backup_meta() -> void:
	if FileAccess.file_exists(Meta.PATH):
		_backup = FileAccess.get_file_as_string(Meta.PATH)
	if FileAccess.file_exists(Game.save_path()):
		_run_backup = FileAccess.get_file_as_string(Game.save_path())


func _restore_meta() -> void:
	if _backup == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Meta.PATH))
	else:
		var f := FileAccess.open(Meta.PATH, FileAccess.WRITE)
		f.store_string(_backup)
		f.close()
	Meta.load_meta()
	if _run_backup == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path()))
	else:
		var g := FileAccess.open(Game.save_path(), FileAccess.WRITE)
		g.store_string(_run_backup)
		g.close()


func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
