class_name Areas
extends RefCounted
## Places connected to the campus by the main road (0.6.0): walk to either end of the road in
## Explore mode and travel to the Beach (east) or the City Market (west). Each area is its own small
## diorama far from the campus in the same 3D world, with its own walls, coins, snacks and people.

const KAMPUS := "kampus"
const PANTAI := "pantai"
const PASAR := "pasar"

const AREAS := {
	"kampus": {
		"name": {"id": "Jelajah Kampus", "en": "Explore Campus"},
		"origin": Vector3.ZERO,
		"bounds": Rect2(-16.6, -13.6, 33.2, 28.8),
		"spawn": Vector3(0.2, 0, 12.6),
	},
	"pantai": {
		"name": {"id": "Jelajah Pantai", "en": "Explore the Beach"},
		"origin": Vector3(64, 0, 0),
		"bounds": Rect2(64 - 14.0, -4.4, 28.0, 16.6),
		"spawn": Vector3(64 - 10.6, 0, 10.0),
		"coins": [Vector3(-3, 0, 6), Vector3(7, 0, 9.4), Vector3(10.4, 0, 1.2), Vector3(-10.2, 0, 0.4), Vector3(2.6, 0, -2.8), Vector3(-5.6, 0, 10.6)],
		"diamond": Vector3(13.2, 0, -3.6),
	},
	"pasar": {
		"name": {"id": "Jelajah Pasar Kota", "en": "Explore the City Market"},
		"origin": Vector3(-64, 0, 0),
		"bounds": Rect2(-64 - 14.0, -6.6, 28.0, 18.8),
		"spawn": Vector3(-64 + 10.6, 0, 10.0),
		"coins": [Vector3(-2, 0, 0.6), Vector3(6.4, 0, -2.6), Vector3(-11.6, 0, -4.6), Vector3(12.2, 0, 1.4), Vector3(0.6, 0, 7.6), Vector3(-7.4, 0, 9.8)],
		"diamond": Vector3(-13.2, 0, -6.0),
	},
}

## Campus road signs that lead out (world positions).
const CAMPUS_EXITS := {
	"pantai": Vector3(15.9, 0, 14.6),
	"pasar": Vector3(-15.9, 0, 14.6),
}

const BEACH_CHATTER := [
	{"id": "Sunset di sini juara, nggak kalah sama Bali.", "en": "The sunset here is top tier, as good as Bali."},
	{"id": "Es kelapanya seger banget, cobain deh.", "en": "The coconut ice is so fresh, try it."},
	{"id": "Lagi healing abis UTS, jangan ganggu ya.", "en": "Healing after midterms, don't disturb me."},
	{"id": "Awas, ombaknya lagi gede!", "en": "Careful, the waves are big today!"},
	{"id": "Katanya ada diamond kebawa ombak ke pojokan...", "en": "They say a diamond washed up in a corner..."},
]
const MARKET_CHATTER := [
	{"id": "Thrift di sini murah-murah, jaket denim cuma goceng!", "en": "The thrift store is cheap, denim jackets for pocket change!"},
	{"id": "Bakso Pak Kumis legendaris, antre aja.", "en": "Pak Kumis's bakso is legendary, just queue."},
	{"id": "Fotokopi buka sampai malam, aman buat ngeprint tugas.", "en": "The copy shop is open late, safe for printing assignments."},
	{"id": "Ke mall cuma ngadem, beli mah enggak.", "en": "I only go to the mall for the AC, not to buy."},
	{"id": "Tawar dulu, jangan langsung bayar!", "en": "Haggle first, don't just pay!"},
]

const SAND := Color("e6c27e")
const SEA := Color("3fa9d9")
const PAVING := Color("b3aa9a")


static func area_name(id: String) -> Dictionary:
	return AREAS.get(id, AREAS[KAMPUS]).name


static func bounds(id: String) -> Rect2:
	return AREAS.get(id, AREAS[KAMPUS]).bounds


## Area holding a world position (by bounds), so tests and pickups know where things are.
static func area_at(p: Vector3) -> String:
	for id in AREAS:
		if (AREAS[id].bounds as Rect2).grow(0.5).has_point(Vector2(p.x, p.z)):
			return id
	return KAMPUS


## Builds the campus exit signs and both areas inside the campus world.
## Returns {"rects": [Rect2], "circles": [Vector3(x, z, r)], "items": [item dicts], "npcs": [VinylChar]}.
static func build(w: CampusWorld) -> Dictionary:
	var out := {"rects": [], "circles": [], "items": [], "npcs": []}
	for to in CAMPUS_EXITS:
		var p: Vector3 = CAMPUS_EXITS[to]
		_signpost(w, p, ">> PANTAI" if to == PANTAI else "PASAR KOTA <<", Color("2fa4d9") if to == PANTAI else Color("ff9f1c"))
		out.circles.append(Vector3(p.x, p.z, 0.15))
		out.items.append(_travel_item("to_" + to, p, to, Loc.T("Jalan ke Pantai", "Walk to the Beach") if to == PANTAI else Loc.T("Jalan ke Pasar Kota", "Walk to the City Market")))
	_build_beach(w, out)
	_build_market(w, out)
	return out


static func _travel_item(id: String, p: Vector3, to: String, label: Dictionary) -> Dictionary:
	return {"id": id, "kind": "travel", "to": to, "pos": p, "label": label, "interact": true, "r": 1.9, "h": 3.0}


static func _signpost(w: CampusWorld, p: Vector3, text: String, color: Color) -> void:
	Mat.add(w, Mat.cyl(0.08, 0.08, 2.4, 8), Mat.vinyl(Color("6b4a33")), p + Vector3(0, 1.2, 0))
	w._sign(text, p + Vector3(0, 2.3, 0.06), 0.0, 52, color)


static func _ground(w: CampusWorld, o: Vector3, color: Color) -> void:
	Mat.add(w, Mat.box(Vector3(30, 0.6, 24)), Mat.matte(color), o + Vector3(0, -0.3, 2))
	Mat.add(w, Mat.box(Vector3(30.2, 1.4, 24.2)), Mat.matte(Color("a8744f")), o + Vector3(0, -1.2, 2))


static func _npc(w: CampusWorld, out: Dictionary, p: Vector3, look: Dictionary, lines: Array) -> void:
	var n := VinylChar.new()
	w.add_child(n)
	n.build(look, "IF")
	n.scale = Vector3.ONE * 0.92
	n.teleport(p)
	n.face(Vector3(0, 0, 1))
	out.npcs.append(n)
	out.items.append({"id": "npc_%d" % n.get_instance_id(), "kind": "npc", "node": n, "moving": true, "interact": true,
		"label": Loc.T("Ngobrol", "Chat"), "r": 1.5, "h": 2.5, "lines": lines})
	out.circles.append(Vector3(p.x, p.z, 0.35))


# --- Beach -------------------------------------------------------------------------------

static func _build_beach(w: CampusWorld, out: Dictionary) -> void:
	var o: Vector3 = AREAS[PANTAI].origin
	_ground(w, o, SAND)
	# Sea along the back with a foam line; the player stays on the sand.
	Mat.add(w, Mat.box(Vector3(30, 0.3, 8.6)), Mat.vinyl(SEA, 0.12), o + Vector3(0, 0.02, -7.4), Vector3.ZERO, Vector3.ONE, false)
	Mat.add(w, Mat.box(Vector3(30, 0.06, 0.5)), Mat.unlit(Color("f4fbff")), o + Vector3(0, 0.2, -3.1), Vector3.ZERO, Vector3.ONE, false)
	for i in 5:
		Mat.add(w, Mat.box(Vector3(2.4, 0.05, 0.16)), Mat.unlit(Color(1, 1, 1, 0.8)), o + Vector3(-11 + i * 5.4, 0.2, -6.4 - (i % 2) * 2.0), Vector3.ZERO, Vector3.ONE, false)
	for p in [Vector3(-12, 0, 8), Vector3(-9, 0, -1.6), Vector3(11, 0, -1.6), Vector3(12.4, 0, 9), Vector3(2, 0, 11.2)]:
		w._palm(o + p)
		out.circles.append(Vector3(o.x + p.x + 0.15, p.z, 0.25))
	# Umbrellas and mats.
	var cols := [Color("ff5a4e"), Color("ffc83d"), Color("7b5cff")]
	for i in 3:
		var p: Vector3 = [Vector3(-4.6, 0, 2.2), Vector3(4.2, 0, 3.4), Vector3(8.2, 0, 6.6)][i]
		Mat.add(w, Mat.cyl(0.05, 0.05, 2.2, 8), Mat.vinyl(Color("f4f1ea")), o + p + Vector3(0, 1.1, 0))
		Mat.add(w, Mat.cyl(0.0, 1.4, 0.55, 16), Mat.vinyl(cols[i], 0.5), o + p + Vector3(0, 2.3, 0))
		Mat.add(w, Mat.box(Vector3(1.0, 0.04, 1.8)), Mat.matte(cols[(i + 1) % 3].lightened(0.3)), o + p + Vector3(1.0, 0.03, 0.4), Vector3.ZERO, Vector3.ONE, false)
		out.circles.append(Vector3(o.x + p.x, p.z, 0.12))
	# Es kelapa muda stall.
	var k := o + Vector3(-8.0, 0, 5.4)
	Mat.add(w, Mat.box(Vector3(2.6, 1.0, 0.9)), Mat.vinyl(Color("a8744f")), k + Vector3(0, 0.5, 0))
	for px in [-1.2, 1.2]:
		Mat.add(w, Mat.cyl(0.05, 0.05, 2.3, 8), Mat.vinyl(Color("6b4a33")), k + Vector3(px, 1.15, -0.3))
	Mat.add(w, Mat.box(Vector3(3.0, 0.08, 1.6)), Mat.vinyl(Color("33c47a"), 0.6), k + Vector3(0, 2.3, 0))
	for i in 4:
		Mat.add(w, Mat.sphere(0.2, 12), Mat.vinyl(Color("6b8e23")), k + Vector3(-0.8 + i * 0.5, 1.2, 0.05))
	w._sign("ES KELAPA MUDA", k + Vector3(0, 2.6, 0.82), 0.0, 40, Color("33c47a"))
	out.rects.append(Rect2(k.x - 1.4, k.z - 0.55, 2.8, 1.1))
	out.items.append({"id": "kelapa", "kind": "kelapa", "pos": k + Vector3(0, 0, 1.1), "label": Loc.T("Minum es kelapa (-12 koin)", "Coconut ice (-12 coins)"), "interact": true, "r": 1.6, "h": 2.8})
	# Sunset bench facing the sea.
	var b := o + Vector3(0.0, 0, -2.2)
	w._bench(b, PI)
	out.rects.append(Rect2(b.x - 0.75, b.z - 0.25, 1.5, 0.5))
	out.items.append({"id": "sunset", "kind": "sunset", "pos": b + Vector3(0, 0, 0.6), "label": Loc.T("Duduk liat sunset", "Sit and watch the sunset"), "interact": true, "r": 1.6, "h": 2.0})
	# Sandcastle.
	var s := o + Vector3(6.4, 0, -0.8)
	var sand := Mat.vinyl(Color("e3c27f"), 0.8)
	Mat.add(w, Mat.box(Vector3(1.2, 0.5, 1.2)), sand, s + Vector3(0, 0.25, 0))
	for c in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5)]:
		Mat.add(w, Mat.cyl(0.18, 0.2, 0.8, 10), sand, s + c + Vector3(0, 0.4, 0))
	Mat.add(w, Mat.cyl(0.02, 0.02, 0.6, 6), Mat.vinyl(Color("6b4a33")), s + Vector3(0, 0.8, 0))
	Mat.add(w, Mat.box(Vector3(0.28, 0.16, 0.02)), Mat.vinyl(Color("e5262c")), s + Vector3(0.14, 1.02, 0))
	out.circles.append(Vector3(s.x, s.z, 0.8))
	out.items.append({"id": "pasir", "kind": "pasir", "pos": s + Vector3(0, 0, 1.2), "label": Loc.T("Benerin istana pasir", "Fix the sandcastle"), "interact": true, "r": 1.6, "h": 1.6})
	# People.
	_npc(w, out, o + Vector3(-2.0, 0, 4.4), {"skin": 2, "hair": "hair_bun", "hair_color": 1, "top": "top_hoodie_pink"}, BEACH_CHATTER)
	_npc(w, out, o + Vector3(9.6, 0, 4.2), {"skin": 3, "hair": "hair_spiky", "hair_color": 0, "top": "top_jersey", "head": "head_cap"}, BEACH_CHATTER)
	_npc(w, out, o + Vector3(-6.2, 0, -1.4), {"skin": 1, "hair": "hair_ponytail", "hair_color": 2, "top": "top_tee", "face": "face_shades"}, BEACH_CHATTER)
	# Way back.
	var back := o + Vector3(-12.6, 0, 11.0)
	_signpost(w, back, "<< KAMPUS", Color("2f6bff"))
	out.circles.append(Vector3(back.x, back.z, 0.15))
	out.items.append(_travel_item("back_pantai", back, KAMPUS, Loc.T("Balik ke kampus", "Back to campus")))


# --- City market -------------------------------------------------------------------------

static func _build_market(w: CampusWorld, out: Dictionary) -> void:
	var o: Vector3 = AREAS[PASAR].origin
	_ground(w, o, PAVING)
	Mat.add(w, Mat.box(Vector3(30, 0.08, 2.6)), Mat.matte(Color("4a4a52")), o + Vector3(0, 0.04, 12.6), Vector3.ZERO, Vector3.ONE, false)
	for i in 7:
		Mat.add(w, Mat.box(Vector3(1.6, 0.02, 0.14)), Mat.unlit(Color("f2f2f2")), o + Vector3(-12 + i * 4.0, 0.09, 12.6), Vector3.ZERO, Vector3.ONE, false)
	# Mall facade along the back.
	var m := w._building(o + Vector3(0, 0, -10.2), Vector3(16, 5.0, 3.2), Color("e9f1f7"))
	w._windows_row(m, Vector3(0, 0, 1.62), 7, 2.1, 3.6, Vector3(0, 0, 1), Vector2(1.5, 1.2))
	w._windows_row(m, Vector3(0, 0, 1.62), 7, 2.1, 1.6, Vector3(0, 0, 1), Vector2(1.5, 1.2))
	w._sign("MALL KOTA", o + Vector3(0, 5.0, -8.5), 0.0, 72, Color("7b5cff"))
	out.rects.append(Rect2(o.x - 8.1, -11.9, 16.2, 3.4))
	# Market stalls with striped tarps and produce.
	var tarp := [Color("ff5a4e"), Color("2f6bff"), Color("33c47a"), Color("ffc83d")]
	var goods := [Color("ff8c42"), Color("e5262c"), Color("8bc34a"), Color("ffd54f")]
	for i in 4:
		var c := o + Vector3(-9.0 + i * 6.0, 0, -4.6)
		Mat.add(w, Mat.box(Vector3(2.6, 0.9, 1.0)), Mat.vinyl(Color("a8744f")), c + Vector3(0, 0.45, 0))
		for px in [-1.2, 1.2]:
			Mat.add(w, Mat.cyl(0.05, 0.05, 2.2, 8), Mat.vinyl(Color("6b4a33")), c + Vector3(px, 1.1, 0.4))
		for j in 4:
			Mat.add(w, Mat.box(Vector3(0.66, 0.06, 1.6)), Mat.vinyl(tarp[i] if j % 2 == 0 else Color("f4f1ea"), 0.6), c + Vector3(-1.0 + j * 0.66, 2.25, 0.1))
		for j in 6:
			Mat.add(w, Mat.sphere(0.13, 8), Mat.vinyl(goods[i]), c + Vector3(-0.9 + j * 0.36, 1.0, (j % 2) * 0.2 - 0.1))
		out.rects.append(Rect2(c.x - 1.35, c.z - 0.55, 2.7, 1.1))
	# Bakso cart.
	var bk := o + Vector3(-4.2, 0, 3.2)
	w._gerobak(bk)
	out.rects.append(Rect2(bk.x - 0.8, bk.z - 0.45, 1.6, 0.9))
	out.items.append({"id": "bakso", "kind": "bakso", "pos": bk + Vector3(0, 0, 1.0), "label": Loc.T("Makan bakso (-15 koin)", "Eat bakso (-15 coins)"), "interact": true, "r": 1.6, "h": 2.4})
	# Thrift shop: opens the style shop.
	var th := w._building(o + Vector3(9.2, 0, 3.4), Vector3(4.2, 3.0, 3.0), Color("ffe1ec"))
	w._gable_roof(th, Vector3(0, 3.3, 0), 4.2, 3.0, 1.0, Color("e85d75"))
	Mat.add(th, Mat.box(Vector3(1.0, 1.8, 0.06)), Mat.vinyl(Color("6b4a33")), Vector3(0, 1.2, 1.52))
	w._sign("THRIFT SHOP", o + Vector3(9.2, 3.0, 4.98), 0.0, 48, Color("e85d75"))
	out.rects.append(Rect2(o.x + 9.2 - 2.2, 3.4 - 1.6, 4.4, 3.2))
	out.items.append({"id": "door_thrift", "kind": "door", "open": "shop", "pos": o + Vector3(9.2, 0, 5.4), "label": Loc.T("Masuk Thrift Shop", "Enter the Thrift Shop"), "interact": true, "r": 1.6, "h": 3.4})
	# Copy & print kiosk.
	var fk := w._building(o + Vector3(-10.0, 0, 3.6), Vector3(3.6, 2.6, 2.6), Color("fff3c4"))
	Mat.add(fk, Mat.box(Vector3(3.9, 0.14, 2.9)), Mat.vinyl(Color("1d2a4d")), Vector3(0, 2.98, 0))
	Mat.add(fk, Mat.box(Vector3(1.6, 0.9, 0.06)), Mat.vinyl(Color("3d5a80"), 0.15), Vector3(0, 1.5, 1.32))
	w._sign("FOTOKOPI & PRINT", o + Vector3(-10.0, 2.5, 5.0), 0.0, 40, Color("1d2a4d"))
	out.rects.append(Rect2(o.x - 10.0 - 1.9, 3.6 - 1.4, 3.8, 2.8))
	out.items.append({"id": "fotokopi", "kind": "fotokopi", "pos": o + Vector3(-10.0, 0, 5.6), "label": Loc.T("Print materi kuliah", "Print lecture notes"), "interact": true, "r": 1.6, "h": 3.0})
	# Parked motors, lamps, a tree.
	for i in 3:
		w._motor(o + Vector3(1.0 + i * 1.3, 0, 10.4), deg_to_rad(90), [Color("33c47a"), Color("e5262c"), Color("2f6bff")][i])
		out.circles.append(Vector3(o.x + 1.0 + i * 1.3, 10.4, 0.55))
	for x in [-11.0, -2.0, 7.0]:
		w._lamp(o + Vector3(x, 0, 11.2))
		out.circles.append(Vector3(o.x + x, 11.2, 0.1))
	w._mango_tree(o + Vector3(4.0, 0, 2.0), 1.1)
	out.circles.append(Vector3(o.x + 4.0, 2.0, 0.34))
	# People.
	_npc(w, out, o + Vector3(-1.0, 0, -2.2), {"skin": 1, "hair": "hair_hijab", "hair_color": 4, "top": "top_cardigan", "back": "back_tote"}, MARKET_CHATTER)
	_npc(w, out, o + Vector3(6.8, 0, 6.6), {"skin": 2, "hair": "hair_bob", "hair_color": 3, "top": "top_denim"}, MARKET_CHATTER)
	_npc(w, out, o + Vector3(-7.4, 0, 6.8), {"skin": 0, "hair": "hair_short", "hair_color": 0, "top": "top_ospek", "back": "back_ransel"}, MARKET_CHATTER)
	# Way back.
	var back := o + Vector3(12.6, 0, 11.0)
	_signpost(w, back, "KAMPUS >>", Color("2f6bff"))
	out.circles.append(Vector3(back.x, back.z, 0.15))
	out.items.append(_travel_item("back_pasar", back, KAMPUS, Loc.T("Balik ke kampus", "Back to campus")))
