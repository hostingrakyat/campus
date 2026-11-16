extends Node
## Usage: THUMB_IDS=hair_bob,top_denim THUMB_OUT=C:/tmp/t.png godot --path game --resolution 400x400 res://tools/thumbs_sheet.tscn
## Dev-only: renders shop thumbnails for the given items into one PNG sheet.
func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var ids: Array = OS.get_environment("THUMB_IDS").split(",")
	var host := Node.new()
	add_child(host)
	var rects: Array = []
	for id in ids:
		rects.append(ItemThumbs.rect(host, id, 256))
	for i in 240:
		await get_tree().process_frame
		if rects.all(func(r): return r.texture != null):
			break
	var sheet := Image.create(256 * 5, 256 * int(ceil(ids.size() / 5.0)), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.6, 0.6, 0.62))
	for i in rects.size():
		if rects[i].texture:
			var img: Image = rects[i].texture.get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((i % 5) * 256, (i / 5) * 256))
	sheet.save_png(OS.get_environment("THUMB_OUT"))
	print("THUMBS saved ", rects.filter(func(r): return r.texture != null).size(), "/", rects.size())
	get_tree().quit()
