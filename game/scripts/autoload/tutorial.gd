extends CanvasLayer
## Interactive tutorial (owner rule): the player performs every real action and a step only advances when
## that action happens. A bouncing pointer and a ring mark the real control; taps pass straight through.
## Runs once (also for old saves that never finished it), can be skipped, and is replayable from Settings.
## UI code marks controls with mark(key, control) and reports actions with notify(event).

signal finished

const STEPS := [
	{"id": "start", "screen": "title", "target": "start_btn", "events": ["new_run"],
		"text": {"id": "Selamat datang! Ketuk Mulai Kuliah Baru buat bikin mahasiswamu.", "en": "Welcome! Tap Start New College Life to create your student."}},
	{"id": "slot", "screen": "week", "target": "slot_row_0", "events": ["slot_opened"],
		"text": {"id": "Ini rencana mingguanmu. Ketuk slot Pagi buat ganti kegiatan.", "en": "This is your weekly plan. Tap the Morning slot to change the activity."}},
	{"id": "pick", "screen": "week", "target": "picker_option_0", "events": ["activity_picked"], "in_modal": true,
		"text": {"id": "Pilih kegiatan. Liat efeknya ke Energi, Mental dan Sosial.", "en": "Pick an activity. Check how it changes Energy, Mental and Social."}},
	{"id": "go", "screen": "week", "target": "go_btn", "events": ["week_started"],
		"text": {"id": "Sip! Ketuk Jalani Minggu Ini.", "en": "Nice! Tap Live This Week."}},
	{"id": "play", "screen": "week", "target": "", "events": ["minigame_done", "week_done"],
		"text": {"id": "Kalau muncul mini-game, ketuk kartu kuning dan hindari kartu gelap!", "en": "When a mini-game pops up, tap the yellow cards and avoid the dark ones!"}},
	{"id": "explore", "screen": "week", "target": "explore_btn", "events": ["explore_opened"],
		"text": {"id": "Sekarang ketuk Jelajah buat jalan-jalan di kampus.", "en": "Now tap Explore to walk around campus."}},
	{"id": "walk", "screen": "week", "target": "joystick", "events": ["explore_moved"],
		"text": {"id": "Geser jari di kiri layar buat jalan. Cari koin!", "en": "Drag on the left of the screen to walk. Find coins!"}},
	{"id": "done", "screen": "week", "target": "explore_done", "events": ["explore_closed"],
		"text": {"id": "Mantap! Ujung jalan raya nyambung ke Pantai & Pasar. Ketuk Selesai buat balik.", "en": "Great! The main road leads to the Beach & Market. Tap Done to go back."}},
]

var step := -1
## The app root (main.gd) sets itself here so the overlay waits while a popup is open.
var host: Node = null
## Screenshot/autoplay runs (--shot=...) keep the overlay off unless the shot is the tutorial itself.
var disabled := false
var screen := ""
var _targets: Dictionary = {}
var _bubble: PanelContainer
var _label: Label
var _arrow: Label
var _ring: Panel
var _t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") and not a.begins_with("--shot=tutorial"):
			disabled = true
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_done() -> bool:
	return bool(Meta.settings.get("tutorial_done", false))


func active() -> bool:
	return step >= 0 and step < STEPS.size()


func current_id() -> String:
	return STEPS[step].id if active() else ""


## Starts the tutorial when it was never finished. With a run already going, the title step is skipped.
func begin_if_needed() -> void:
	if disabled or is_done() or active():
		return
	step = 1 if Game.has_run() or not Game.s.is_empty() else 0
	_refresh()


## Settings > Replay tutorial.
func restart() -> void:
	Meta.settings["tutorial_done"] = false
	Meta.save_meta()
	step = -1
	begin_if_needed()


func skip() -> void:
	_finish()


## Screens call this when they appear so the bubble only shows on the right screen.
func on_screen(name: String) -> void:
	screen = name
	_refresh()


func mark(key: String, control: Control) -> void:
	_targets[key] = weakref(control)


## A real player action happened. Advances only when it is the action the current step waits for.
func notify(event: String) -> void:
	if not active():
		return
	if not (event in STEPS[step].events):
		return
	step += 1
	Audio.play("good", -8.0)
	if step >= STEPS.size():
		_finish()
	else:
		_refresh()


func _finish() -> void:
	step = -1
	Meta.settings["tutorial_done"] = true
	Meta.save_meta()
	_hide_all()
	finished.emit()


# --- Overlay ----------------------------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_ring = Panel.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(1, 0.78, 0.24, 0.12)
	rs.border_color = Color("ffc83d")
	rs.set_border_width_all(6)
	rs.set_corner_radius_all(26)
	_ring.add_theme_stylebox_override("panel", rs)
	root.add_child(_ring)
	_arrow = Label.new()
	_arrow.text = "v"
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.add_theme_font_override("font", load("res://assets/fonts/Fredoka.ttf"))
	_arrow.add_theme_font_size_override("font_size", 72)
	_arrow.add_theme_color_override("font_color", Color("ffc83d"))
	_arrow.add_theme_color_override("font_outline_color", Kit.INK)
	_arrow.add_theme_constant_override("outline_size", 16)
	root.add_child(_arrow)
	_bubble = Kit.panel(Color(0.12, 0.09, 0.2, 0.94), 24, 16)
	_bubble.name = "TutorialBubble"
	_bubble.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bubble.offset_left = 24
	_bubble.offset_right = -24
	_bubble.offset_top = 300
	root.add_child(_bubble)
	var row := Kit.hbox(12)
	_bubble.add_child(row)
	_label = Kit.label("", 22, Color.WHITE, Kit.font_bold, HORIZONTAL_ALIGNMENT_LEFT, true)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_label)
	var skip_btn := Kit.compact(Kit.button(Loc.T("Lewati", "Skip"), Kit.ORANGE, skip, 18, 52, false), 12)
	skip_btn.name = "SkipTutorial"
	skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(skip_btn)


## Built on first use: the theme fonts (Kit) only exist once the UI has started.
func _ensure_built() -> void:
	if _bubble == null:
		_build()


func _blocked() -> bool:
	return host != null and host.has_method("has_modal") and host.has_modal() and not STEPS[step].get("in_modal", false)


func _hide_all() -> void:
	if _bubble:
		_bubble.visible = false
		_arrow.visible = false
		_ring.visible = false


func _refresh() -> void:
	if not active() or STEPS[step].screen != screen:
		_hide_all()
		return
	_ensure_built()
	if _blocked():
		_hide_all()
		return
	_bubble.visible = true
	_label.text = Loc.main(STEPS[step].text)


func _target() -> Control:
	if not active():
		return null
	var key: String = STEPS[step].target
	if key == "" or not _targets.has(key):
		return null
	var c: Variant = (_targets[key] as WeakRef).get_ref()
	if c == null or not (c as Control).is_visible_in_tree():
		return null
	return c


func _process(delta: float) -> void:
	_t += delta
	if not active() or _bubble == null:
		return
	var want: bool = STEPS[step].screen == screen and not _blocked()
	if want != _bubble.visible:
		_refresh()
	if not _bubble.visible:
		return
	var c := _target()
	_ring.visible = c != null
	_arrow.visible = c != null
	if c == null:
		return
	var r := c.get_global_rect()
	if r.size.x > 600:
		r = Rect2(r.position.x + r.size.x * 0.5 - 300, r.position.y, 600, r.size.y)
	_ring.position = r.position - Vector2(8, 8)
	_ring.size = r.size + Vector2(16, 16)
	_arrow.position = Vector2(r.get_center().x - 20, r.position.y - 92 + sin(_t * 6.0) * 10.0)
	# Keep the bubble away from the target: top half target -> bubble low, and the other way round.
	var vh := get_viewport().get_visible_rect().size.y
	_bubble.offset_top = vh * 0.62 if r.get_center().y < vh * 0.45 else 250.0
	_bubble.offset_bottom = _bubble.offset_top
