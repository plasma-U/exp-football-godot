extends RefCounted
class_name FilmstripComposer

## Zero-dependency Godot Image grid stitcher with a built-in 5x7 ASCII pixel font.

const HEADER_HEIGHT: int = 28
const BORDER_WIDTH: int = 2

const HEADER_BG := Color(0.08, 0.09, 0.11, 1.0)
const BORDER_OK := Color(0.28, 0.32, 0.38, 1.0)
const BORDER_ANOMALY := Color(0.92, 0.18, 0.18, 1.0)
const TEXT_TOP_OK := Color(0.95, 0.97, 1.0, 1.0)
const TEXT_BOTTOM_OK := Color(0.96, 0.78, 0.28, 1.0)
const TEXT_ANOMALY := Color(1.0, 0.36, 0.32, 1.0)

const FONT_W: int = 5
const FONT_H: int = 7
const GLYPHS: Dictionary = {
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11100", "10010", "10001", "10001", "10001", "10010", "11100"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
	".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
	":": ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"_": ["00000", "00000", "00000", "00000", "00000", "00000", "11111"],
	"/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
	"(": ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
	")": ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
	"=": ["00000", "00000", "11111", "00000", "11111", "00000", "00000"],
	"+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
	"!": ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
	"#": ["01010", "11111", "01010", "01010", "11111", "01010", "00000"],
	"|": ["00100", "00100", "00100", "00100", "00100", "00100", "00100"],
	",": ["00000", "00000", "00000", "00000", "00100", "00100", "01000"],
	"%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
}


static func compose_and_save(
	frames: Array[Dictionary],
	out_path: String,
	cols: int = 4,
	cell_w: int = 426,
	cell_h: int = 240
) -> Dictionary:
	var count: int = frames.size()
	if count <= 0:
		return {
			"saved": false,
			"path": out_path,
			"width": 0,
			"height": 0,
			"frame_count": 0,
		}

	var safe_cols: int = clampi(cols, 1, count)
	var rows: int = int(ceili(float(count) / float(safe_cols)))
	var tile_h: int = cell_h + HEADER_HEIGHT
	var atlas_w: int = safe_cols * cell_w
	var atlas_h: int = rows * tile_h

	var atlas: Image = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	atlas.fill(HEADER_BG)

	for i: int in range(count):
		var frame: Dictionary = frames[i]
		var col: int = i % safe_cols
		var row: int = int(i / safe_cols)
		var ox: int = col * cell_w
		var oy: int = row * tile_h
		var has_anomaly: bool = bool(frame.get("has_anomaly", false))
		var label_top: String = str(frame.get("label_top", ""))
		var label_bottom: String = str(frame.get("label_bottom", ""))

		atlas.fill_rect(Rect2i(ox, oy, cell_w, HEADER_HEIGHT), HEADER_BG)

		var img_var: Variant = frame.get("image", null)
		if img_var is Image:
			var src: Image = (img_var as Image).duplicate() as Image
			if src.get_format() != Image.FORMAT_RGBA8:
				src.convert(Image.FORMAT_RGBA8)
			if src.get_width() != cell_w or src.get_height() != cell_h:
				src.resize(cell_w, cell_h, Image.INTERPOLATE_BILINEAR)
			atlas.blit_rect(src, Rect2i(0, 0, cell_w, cell_h), Vector2i(ox, oy + HEADER_HEIGHT))

		var top_col: Color = TEXT_ANOMALY if has_anomaly else TEXT_TOP_OK
		var bot_col: Color = TEXT_ANOMALY if has_anomaly else TEXT_BOTTOM_OK
		var max_chars: int = maxi(1, int((cell_w - 12) / (FONT_W + 1)))
		_draw_text(atlas, label_top.substr(0, max_chars), ox + 6, oy + 4, top_col)
		_draw_text(atlas, label_bottom.substr(0, max_chars), ox + 6, oy + 16, bot_col)

		var border_col: Color = BORDER_ANOMALY if has_anomaly else BORDER_OK
		_draw_border(atlas, ox, oy, cell_w, tile_h, BORDER_WIDTH, border_col)

	var parent_dir: String = out_path.get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var err: Error = atlas.save_png(out_path)
	return {
		"saved": err == OK,
		"path": out_path,
		"width": atlas_w,
		"height": atlas_h,
		"frame_count": count,
	}


static func _draw_text(img: Image, text: String, x: int, y: int, color: Color) -> void:
	var upper: String = text.to_upper()
	var img_w: int = img.get_width()
	var img_h: int = img.get_height()
	var cx: int = x
	for idx: int in range(upper.length()):
		var ch: String = upper.substr(idx, 1)
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "])
		for ry: int in range(FONT_H):
			var row_bits: String = str(rows[ry])
			var py: int = y + ry
			if py < 0 or py >= img_h:
				continue
			for rx: int in range(FONT_W):
				if row_bits.substr(rx, 1) == "1":
					var px: int = cx + rx
					if px >= 0 and px < img_w:
						img.set_pixel(px, py, color)
		cx += FONT_W + 1


static func _draw_border(img: Image, ox: int, oy: int, w: int, h: int, thickness: int, color: Color) -> void:
	var t: int = maxi(1, thickness)
	img.fill_rect(Rect2i(ox, oy, w, t), color)
	img.fill_rect(Rect2i(ox, oy + h - t, w, t), color)
	img.fill_rect(Rect2i(ox, oy, t, h), color)
	img.fill_rect(Rect2i(ox + w - t, oy, t, h), color)
