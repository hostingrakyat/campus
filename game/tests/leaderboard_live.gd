extends Node
## Manual live check against https://hostingrakyat.co.id/api/mahasigma/ (not part of the normal suite):
##   MS_LEADERBOARD=1 godot --headless --path game res://tests/leaderboard_live.tscn
## Submits one run as "Tes Claude"; hide it afterwards: python hostingrakyat-v2/mahasigma-api/bin/admin.py find "Tes Claude"
## meta.json is backed up and restored.

func _ready() -> void:
	var backup: Variant = FileAccess.get_file_as_string(Meta.PATH) if FileAccess.file_exists(Meta.PATH) else null
	Meta.settings.erase("lb_pending")
	Meta.settings["lb_profile"] = {"install_id": "c1a0de".repeat(5) + "00", "nickname": "Tes Claude", "country": "ID"}
	Leaderboard.record_run(Leaderboard.sigma_score(3.71, 8, "cumlaude"), 96, "cumlaude", true)
	var r: Variant = await Leaderboard.submitted
	print("LIVE SUBMIT: ", r)
	var got: Array = []
	Leaderboard.fetch_top("week", "", func(d: Dictionary): got.append(d))
	while got.is_empty():
		await get_tree().process_frame
	print("LIVE TOP rows=%d me=%s" % [got[0].get("rows", []).size(), got[0].get("me")])
	if backup != null:
		var f := FileAccess.open(Meta.PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	get_tree().quit()
