extends Node
## Owns the current run: wraps Sim rules with saving, signals and cross-run (Meta) effects.

signal changed

## Three save slots (players asked for "save-savean" in a Play review). The slot in use is kept in
## Meta.settings.slot; the pre-0.6 single save (user://run.json) moves into slot 1 on first launch.
const SLOT_COUNT := 3
const LEGACY_PATH := "user://run.json"

var s: Dictionary = {}
var rng := RandomNumberGenerator.new()
var last_report: Dictionary = {}
var pending_notes: Array = []
var slot := 1


func _ready() -> void:
	rng.randomize()
	_migrate_legacy()
	slot = clampi(int(Meta.settings.get("slot", 1)), 1, SLOT_COUNT)
	# The slot in use was emptied (ending, delete): fall back to a slot that still has a run.
	if not has_run():
		for i in range(1, SLOT_COUNT + 1):
			if FileAccess.file_exists(slot_path(i)):
				slot = i
				break


static func slot_path(i: int) -> String:
	return "user://run_%d.json" % i


## Path of the slot in use (tests back it up and restore it).
func save_path() -> String:
	return slot_path(slot)


func _migrate_legacy() -> void:
	if FileAccess.file_exists(LEGACY_PATH) and not FileAccess.file_exists(slot_path(1)):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(LEGACY_PATH), ProjectSettings.globalize_path(slot_path(1)))


func use_slot(i: int) -> void:
	slot = clampi(i, 1, SLOT_COUNT)
	s = {}
	Meta.settings.slot = slot
	Meta.save_meta()


## Summary of a slot for the slot picker, or {} when it is empty or unreadable.
func slot_info(i: int) -> Dictionary:
	var d := _read(slot_path(i))
	if d.is_empty():
		return {}
	return {"name": str(d.get("name", "?")), "prodi": str(d.get("prodi", "")), "sem": int(d.get("sem", 1)), "week": int(d.get("week", 1))}


## First empty slot, or 0 when all are full.
func free_slot() -> int:
	for i in range(1, SLOT_COUNT + 1):
		if not FileAccess.file_exists(slot_path(i)):
			return i
	return 0


func delete_slot(i: int) -> void:
	if FileAccess.file_exists(slot_path(i)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(i)))
	if i == slot:
		s = {}


func has_run() -> bool:
	return FileAccess.file_exists(save_path())


func new_run(player_name: String, prodi: String, look: Dictionary, carry_coins: int = 0) -> void:
	rng.randomize()
	s = Sim.new_state(player_name, prodi, look, rng, carry_coins)
	Sim.enter_semester(s)
	Meta.runs += 1
	Meta.save_meta()
	save_run()
	changed.emit()


func load_run() -> bool:
	var d := _read(save_path())
	if d.is_empty():
		return false
	s = d
	changed.emit()
	return true


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary) or d.get("v", 0) != 1:
		return {}
	return d


func save_run() -> void:
	if s.is_empty() or s.phase == "ending":
		return
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		push_warning("run save failed: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(s))


## Removes the save file of the slot in use but keeps `s` (the ending screen still reads it).
func clear_run() -> void:
	if FileAccess.file_exists(save_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path()))


func touch() -> void:
	save_run()
	changed.emit()


# --- Shop & wardrobe ---------------------------------------------------------

func buy_item(id: String) -> Dictionary:
	var it: Dictionary = Data.ITEMS[id]
	if Meta.owns(id):
		return _r(false, "Sudah punya.", "Already owned.")
	if it.get("limited", false) or it.get("npc", false) or not (it.has("price_c") or it.has("price_d")):
		return _r(false, "Barang ini nggak dijual.", "This item is not for sale.")
	if it.has("price_d"):
		if Meta.diamonds < it.price_d:
			return _r(false, "Diamond kurang.", "Not enough diamonds.")
		Meta.add_diamonds(-int(it.price_d))
	else:
		if s.is_empty():
			return _r(false, "Mulai kuliah dulu untuk belanja pakai koin.", "Start a run to shop with coins.")
		if s.coins < it.price_c:
			return _r(false, "Koin kurang. Tahan dulu khilafnya.", "Not enough coins. Hold off on the impulse buy.")
		s.coins -= int(it.price_c)
		s.stats.spent_khilaf += int(it.price_c)
	Meta.grant_item(id)
	touch()
	return _r(true, "Dibeli! Cek di Lemari.", "Purchased! Check your Wardrobe.")


func equip(id: String) -> void:
	if s.is_empty() or not Meta.owns(id):
		return
	s.look[Data.ITEMS[id].slot] = id
	touch()


func buy_consumable(id: String) -> Dictionary:
	var c: Dictionary = Data.CONSUMABLES[id]
	if c.has("price_d"):
		if Meta.diamonds < c.price_d:
			return _r(false, "Diamond kurang.", "Not enough diamonds.")
		Meta.add_diamonds(-int(c.price_d))
	else:
		if s.coins < c.price_c:
			return _r(false, "Koin kurang.", "Not enough coins.")
		s.coins -= int(c.price_c)
	for k in c.fx:
		Sim._apply_fx(s, k, c.fx[k])
	touch()
	return _r(true, "Glek! Energi naik.", "Gulp! Energy up.")


func exchange_diamonds() -> Dictionary:
	var ex: Dictionary = Data.DIAMOND_TO_COIN
	if Meta.diamonds < ex.diamonds:
		return _r(false, "Diamond kurang.", "Not enough diamonds.")
	Meta.add_diamonds(-int(ex.diamonds))
	s.coins += int(ex.coins)
	touch()
	return _r(true, "Ditukar ke %d koin." % ex.coins, "Exchanged for %d coins." % ex.coins)


# --- Jobs ----------------------------------------------------------------------

func job_block_reason(id: String) -> Dictionary:
	var j: Dictionary = Data.JOBS[id]
	if j.has("prodi") and j.prodi != s.prodi:
		return Loc.T("Khusus prodi %s." % Loc.main(Data.PRODI[j.prodi].name), "%s majors only." % Data.PRODI[j.prodi].name.en)
	if s.sem < int(j.get("min_sem", 1)):
		return Loc.T("Minimal semester %d." % j.min_sem, "Semester %d or above." % j.min_sem)
	if j.has("min_ipk") and (s.history.is_empty() or Sim.ipk(s) < j.min_ipk):
		return Loc.T("IPK minimal %.2f." % j.min_ipk, "GPA %.2f or above." % j.min_ipk)
	return {}


func take_job(id: String) -> void:
	s.job = id
	s.job_izin = 0
	touch()


func quit_job() -> void:
	s.job = ""
	s.job_izin = 0
	touch()


# --- Flow ----------------------------------------------------------------------

func pay_ukt(method: String) -> Dictionary:
	var r := Sim.pay_ukt(s, method, rng)
	touch()
	return r


func confirm_krs(codes: Array, cls: Dictionary) -> void:
	Sim.set_krs(s, codes, cls, rng)
	touch()


## This week's news (rolled once per week, saved).
func ensure_week() -> Dictionary:
	var m := Sim.ensure_week_mod(s, rng)
	save_run()
	return m


func suggest_plan() -> Array:
	ensure_week()
	return Sim.default_plan(s, rng)


func run_week(plan: Array) -> Dictionary:
	var r := Sim.run_week(s, plan, rng)
	touch()
	return r


## Bonus for an activity's mini-game. Returns the fx that were applied.
func apply_minigame(action: String, score: float) -> Dictionary:
	var fx := MiniGames.apply(s, action, score)
	touch()
	return fx


# --- Free exploration (campus walk between weeks) -------------------------------

## This week's exploration progress; resets every week (the hidden diamond once per semester).
func explore_state() -> Dictionary:
	var key := int(s.sem) * 100 + int(s.week)
	var st: Dictionary = s.get("explore", {})
	if int(st.get("wk", -1)) != key:
		st = {"wk": key, "coins": [], "chat": 0, "done": [], "dia_sem": int(st.get("dia_sem", 0))}
		s["explore"] = st
	return st


## Rewards found while exploring. kind: coin | diamond | chat | cat | jajan | buku | goal | kelapa | bakso | sunset | pasir | fotokopi.
## Returns the fx applied ({} when already claimed this week).
func explore_reward(kind: String, id: String = "") -> Dictionary:
	var st := explore_state()
	var fx := {}
	match kind:
		"coin":
			if id in st.coins:
				return {}
			st.coins.append(id)
			fx = {"coins": Data.EXPLORE_COIN}
		"diamond":
			if int(st.dia_sem) == int(s.sem):
				return {}
			st.dia_sem = int(s.sem)
			Meta.add_diamonds(1)
			touch()
			return {"diamonds": 1}
		"chat":
			st.chat = int(st.chat) + 1
			if st.chat > 3:
				return {}
			fx = {"social": 1}
		_:
			if kind in st.done:
				return {}
			match kind:
				"cat":
					fx = {"mental": 3}
				"jajan":
					if s.coins < 10:
						return {}
					fx = {"coins": -10, "energy": 4, "mental": 2}
				"buku":
					fx = {"knowledge": 0.2} if Sim.has_classes(s) else {"mental": 1}
				"goal":
					fx = {"mental": 2}
				# 0.6.0 connected areas (Areas): beach and city market.
				"kelapa":
					if s.coins < 12:
						return {}
					fx = {"coins": -12, "energy": 4, "mental": 3}
				"bakso":
					if s.coins < 15:
						return {}
					fx = {"coins": -15, "energy": 6, "mental": 1}
				"sunset":
					fx = {"mental": 5}
				"pasir":
					fx = {"mental": 2}
				"fotokopi":
					fx = {"knowledge": 0.2} if Sim.has_classes(s) else {"mental": 1}
			st.done.append(kind)
	for k in fx:
		Sim._apply_fx(s, k, fx[k])
	touch()
	return fx


func pick_event() -> Dictionary:
	return Sim.pick_event(s, rng)


func choose(ev: Dictionary, idx: int) -> Dictionary:
	var r := Sim.apply_choice(s, ev, idx, rng)
	if r.fx.has("item"):
		Meta.grant_item(r.fx.item)
	touch()
	return r


## Advances the calendar after a week's events. Returns "week", "khs" or "ending".
func end_week() -> String:
	if s.phase == "ending":
		return "ending"
	s.week += 1
	if s.week > Data.WEEKS_PER_SEMESTER:
		last_report = Sim.finish_semester(s, rng)
		touch()
		return "khs"
	touch()
	return "week"


## Called after the KHS screen. Returns "ending" or "ukt".
func after_khs() -> String:
	if Sim.evaluate(s) != "":
		return "ending"
	pending_notes = Sim.next_semester(s)
	touch()
	return "ukt"


func switch_major(new_prodi: String) -> void:
	s.ending = "pindah"
	s.flags["pindah_to"] = new_prodi
	s.phase = "ending"


## Records the ending in the gallery and removes the save. Returns true when unlocked for the first time.
func finalize_ending() -> bool:
	var first := Meta.record_ending(s.ending, s.name)
	clear_run()
	return first


func _r(ok: bool, i: String, e: String) -> Dictionary:
	return {"ok": ok, "msg": {"id": i, "en": e}}
