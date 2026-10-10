class_name ItemThumbs
extends Node
## Pictures for shop items, rendered once offscreen and cached: cosmetics on a mini character in the
## player's own skin/hair/major colors, snacks as little 3D props. rect() hands back a TextureRect at once
## and fills it in when the picture is ready, so opening the shop never waits on rendering.

const PX := 256

static var _cache: Dictionary = {}
static var _inst: ItemThumbs

var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _queue: Array = []
var _busy := false


static func rect(host: Node, id: String, px: int = 96) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := _key(id)
	if _cache.has(key):
		r.texture = _cache[key]
	else:
		_instance(host)._enqueue(key, id, r)
	return r


## Cosmetics are drawn on the player's character, so their colors are part of the cache key.
static func _key(id: String) -> String:
	if not Data.ITEMS.has(id):
		return id
	var look := _base_look()
	return "%s|%s|%s|%s" % [id, look.get("skin", 1), look.get("hair_color", 0), _prodi()]


static func _base_look() -> Dictionary:
	return (Game.s.look if not Game.s.is_empty() else Data.DEFAULT_LOOK).duplicate()


static func _prodi() -> String:
	return Game.s.get("prodi", "IF") if not Game.s.is_empty() else "IF"


static func _instance(host: Node) -> ItemThumbs:
	if _inst == null or not is_instance_valid(_inst):
		_inst = ItemThumbs.new()
		host.get_tree().root.add_child(_inst)
	return _inst


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(PX, PX)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("fff3e0")
	env.environment.ambient_light_energy = 0.6
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(30), 0)
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)


func _enqueue(key: String, id: String, r: TextureRect) -> void:
	for job in _queue:
		if job.key == key:
			job.rects.append(r)
			return
	_queue.append({"key": key, "id": id, "rects": [r]})
	if not _busy:
		_pump()


func _pump() -> void:
	_busy = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	while not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		if not _cache.has(job.key):
			_stage(job.id)
			# Two finished frames: the first can still show the previous subject.
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			_cache[job.key] = ImageTexture.create_from_image(_vp.get_texture().get_image())
		for r in job.rects:
			if is_instance_valid(r):
				r.texture = _cache[job.key]
				r.modulate.a = 0.0
				r.create_tween().tween_property(r, "modulate:a", 1.0, 0.2)
	for c in _holder.get_children():
		c.queue_free()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_busy = false


func _stage(id: String) -> void:
	for c in _holder.get_children():
		c.free()
	if Data.ITEMS.has(id):
		_stage_item(id)
	else:
		_stage_snack(id)


## Frames `center` with an orthographic view `size` units tall, from slightly above.
func _frame(center: Vector3, size: float) -> void:
	_cam.size = size
	_cam.position = center + Vector3(0, 0.6, 6)
	_cam.look_at(center, Vector3.UP)


func _stage_item(id: String) -> void:
	var it: Dictionary = Data.ITEMS[id]
	var look := _base_look()
	look[it.slot] = id
	if it.slot == "hair":
		look["head"] = "head_none"
	var c := VinylChar.new()
	_holder.add_child(c)
	c.build(look, _prodi())
	c.set_process(false)
	match it.slot:
		"hair", "head", "face":
			c.rotation.y = -0.45
			_frame(Vector3(0, 1.52, 0), 1.75)
		"top":
			c.rotation.y = -0.4
			_frame(Vector3(0, 0.8, 0), 1.5)
		"back":
			c.rotation.y = PI + 0.7
			_frame(Vector3(0, 0.85, 0), 1.7)
		_:
			c.rotation.y = -0.3
			_frame(Vector3(0, 1.0, 0), 2.8)


func _stage_snack(id: String) -> void:
	var root := Node3D.new()
	_holder.add_child(root)
	match id:
		"kopi_sachet":
			var paper := Mat.vinyl(Color("6b3e26"), 0.35)
			Mat.add(root, Mat.box(Vector3(0.62, 0.9, 0.07)), paper, Vector3.ZERO)
			Mat.add(root, Mat.box(Vector3(0.64, 0.08, 0.075)), Mat.vinyl(Color("8a5a3c"), 0.35), Vector3(0, 0.44, 0))
			Mat.add(root, Mat.box(Vector3(0.63, 0.2, 0.074)), Mat.vinyl(Color("ffb547"), 0.35), Vector3(0, 0.16, 0))
			Mat.add(root, Mat.cyl(0.13, 0.13, 0.02, 24), Mat.vinyl(Color("f4f1ea"), 0.3), Vector3(0, -0.16, 0.04), Vector3(PI / 2, 0, 0))
			Mat.add(root, Mat.sphere(0.07, 16), Mat.vinyl(Color("4a2f22"), 0.3), Vector3(0, -0.16, 0.05), Vector3.ZERO, Vector3(0.75, 1, 0.4))
			root.rotation = Vector3(0.1, -0.45, 0.12)
			_frame(Vector3.ZERO, 1.3)
		"es_kopi_aren":
			Mat.add(root, Mat.cyl(0.25, 0.22, 0.24, 28), Mat.vinyl(Color("5a3418"), 0.25), Vector3(0, -0.28, 0))
			Mat.add(root, Mat.cyl(0.29, 0.25, 0.4, 28), Mat.vinyl(Color("c8935a"), 0.25), Vector3(0, 0.04, 0))
			Mat.add(root, Mat.cyl(0.3, 0.29, 0.14, 28), Mat.vinyl(Color("f2e2c4"), 0.3), Vector3(0, 0.31, 0))
			Mat.add(root, Mat.hemi(0.31, 28), Mat.vinyl(Color(1, 1, 1, 1), 0.1), Vector3(0, 0.38, 0), Vector3.ZERO, Vector3(1, 0.45, 1))
			Mat.add(root, Mat.cyl(0.03, 0.03, 0.6, 12), Mat.vinyl(Color("33c47a"), 0.3), Vector3(0.08, 0.62, 0), Vector3(0, 0, 0.2))
			root.rotation = Vector3(0.15, -0.3, 0)
			_frame(Vector3(0, 0.12, 0), 1.55)
		"nasi_padang":
			Mat.add(root, Mat.cyl(0.62, 0.5, 0.06, 32), Mat.vinyl(Color("f4f1ea"), 0.3), Vector3.ZERO)
			Mat.add(root, Mat.cyl(0.52, 0.52, 0.02, 32), Mat.vinyl(Color("2f8f4e"), 0.45), Vector3(0, 0.04, 0))
			Mat.add(root, Mat.hemi(0.3, 24), Mat.vinyl(Color("fffaf0"), 0.55), Vector3(-0.12, 0.05, -0.02), Vector3.ZERO, Vector3(1, 0.85, 1))
			for p in [Vector3(0.22, 0.1, 0.08), Vector3(0.32, 0.1, -0.08), Vector3(0.18, 0.1, -0.16)]:
				Mat.add(root, Mat.box(Vector3(0.15, 0.1, 0.13)), Mat.vinyl(Color("5a2e1a"), 0.4), p, Vector3(0, p.x * 4.0, 0.1))
			Mat.add(root, Mat.sphere(0.08, 16), Mat.vinyl(Color("e8402e"), 0.3), Vector3(0.12, 0.08, 0.3), Vector3.ZERO, Vector3(1, 0.5, 1))
			Mat.add(root, Mat.sphere(0.1, 16), Mat.vinyl(Color("4f9d3a"), 0.4), Vector3(-0.32, 0.08, 0.26), Vector3.ZERO, Vector3(1.2, 0.45, 1))
			root.rotation = Vector3(0.55, -0.3, 0)
			_frame(Vector3(0, 0.05, 0), 1.45)
		"energy_drink":
			Mat.add(root, Mat.cyl(0.2, 0.2, 0.66, 32), Mat.vinyl(Color("7b5cff"), 0.2), Vector3.ZERO)
			Mat.add(root, Mat.cyl(0.205, 0.205, 0.12, 32), Mat.vinyl(Color("ffd84d"), 0.25), Vector3(0, -0.14, 0))
			Mat.add(root, Mat.cyl(0.17, 0.2, 0.05, 32), Mat.vinyl(Color("c9c9d6"), 0.15), Vector3(0, 0.355, 0))
			Mat.add(root, Mat.cyl(0.2, 0.17, 0.04, 32), Mat.vinyl(Color("c9c9d6"), 0.15), Vector3(0, -0.35, 0))
			Mat.add(root, Mat.box(Vector3(0.07, 0.26, 0.03)), Mat.vinyl(Color("ffd84d"), 0.25), Vector3(-0.02, 0.12, 0.2), Vector3(0, 0, 0.45))
			Mat.add(root, Mat.box(Vector3(0.07, 0.2, 0.03)), Mat.vinyl(Color("ffd84d"), 0.25), Vector3(0.04, -0.0, 0.2), Vector3(0, 0, 0.45))
			root.rotation = Vector3(0.15, -0.4, 0.1)
			_frame(Vector3.ZERO, 1.05)
		_:
			Mat.add(root, Mat.sphere(0.3, 24), Mat.vinyl(Color("c9c2d6")), Vector3.ZERO)
			_frame(Vector3.ZERO, 1.2)
