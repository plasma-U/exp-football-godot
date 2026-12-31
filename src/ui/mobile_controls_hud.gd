class_name MobileControlsHUD
extends Control

## On-screen mobile-style 4-button contextual control overlay:
## - Bottom-left translucent virtual joystick (multi-touch + mouse drag)
## - Bottom-right 4-button diamond (I / J / K / L mirror keys + touch/mouse)
## - Contextual Attack / Set-Piece / Defend / Shootout GK labels & colors
## - Live circular charge ring around the active charging button

signal move_vector_changed(vec: Vector2)
signal button_changed(slot_idx: int, pressed: bool)

const KEY_GLYPHS: Array[String] = ["I", "J", "K", "L"]

const MODE_DEFS: Dictionary = {
	&"attack": [
		{"label": "THROUGH", "color": Color(0.16, 0.72, 0.90, 0.88)},
		{"label": "PASS", "color": Color(0.20, 0.54, 0.96, 0.90)},
		{"label": "SHOOT", "color": Color(0.92, 0.26, 0.22, 0.92)},
		{"label": "DASH", "color": Color(0.14, 0.74, 0.40, 0.90)},
	],
	&"set_piece_lob": [
		{"label": "CROSS", "color": Color(0.16, 0.72, 0.90, 0.90)},
		{"label": "PASS", "color": Color(0.20, 0.54, 0.96, 0.90)},
		{"label": "SHOOT", "color": Color(0.92, 0.26, 0.22, 0.92)},
		{"label": "DASH", "color": Color(0.14, 0.74, 0.40, 0.90)},
	],
	&"defend": [
		{"label": "SWITCH", "color": Color(0.92, 0.66, 0.14, 0.90)},
		{"label": "PRESS", "color": Color(0.22, 0.58, 0.90, 0.90)},
		{"label": "SLIDE", "color": Color(0.86, 0.20, 0.24, 0.92)},
		{"label": "DASH", "color": Color(0.14, 0.74, 0.40, 0.90)},
	],
	&"shootout_gk": [
		{"label": "STAY", "color": Color(0.45, 0.62, 0.82, 0.90)},
		{"label": "DIVE L", "color": Color(0.20, 0.56, 0.96, 0.92)},
		{"label": "DIVE R", "color": Color(0.20, 0.56, 0.96, 0.92)},
		{"label": "HIGH", "color": Color(0.92, 0.68, 0.16, 0.90)},
	],
}

var _enabled: bool = false
var _context_mode: StringName = &""

var _joystick: _VirtualJoystick = null
var _diamond: Control = null
var _btn_nodes: Array[_ActionPadButton] = []
var _btn_pressed: PackedByteArray = PackedByteArray([0, 0, 0, 0])
var _btn_colors: Array[Color] = [
	Color(0.16, 0.72, 0.90, 0.88),
	Color(0.20, 0.54, 0.96, 0.90),
	Color(0.92, 0.26, 0.22, 0.92),
	Color(0.14, 0.74, 0.40, 0.90),
]


func _init() -> void:
	name = "MobileControlsHUD"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func _build_ui() -> void:
	# Bottom-left virtual joystick
	_joystick = _VirtualJoystick.new()
	_joystick.name = "VirtualJoystick"
	_joystick.anchor_left = 0.0
	_joystick.anchor_right = 0.0
	_joystick.anchor_top = 1.0
	_joystick.anchor_bottom = 1.0
	_joystick.offset_left = 24.0
	_joystick.offset_top = -186.0
	_joystick.offset_right = 184.0
	_joystick.offset_bottom = -26.0
	_joystick.move_vector_changed.connect(func(v: Vector2) -> void:
		move_vector_changed.emit(v)
	)
	add_child(_joystick)

	# Bottom-right 4-button diamond container
	_diamond = Control.new()
	_diamond.name = "ActionDiamond"
	_diamond.anchor_left = 1.0
	_diamond.anchor_right = 1.0
	_diamond.anchor_top = 1.0
	_diamond.anchor_bottom = 1.0
	_diamond.offset_left = -274.0
	_diamond.offset_right = -18.0
	_diamond.offset_top = -246.0
	_diamond.offset_bottom = -14.0
	_diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_diamond)

	# Diamond slot coordinates inside 256x232 box (each button 78x78)
	var positions: Array[Vector2] = [
		Vector2(89.0, 2.0),     # 0: TOP (I) - THROUGH / SWITCH
		Vector2(4.0, 78.0),     # 1: LEFT (J) - PASS / PRESS
		Vector2(89.0, 150.0),   # 2: BOTTOM (K) - SHOOT / SLIDE
		Vector2(174.0, 78.0),   # 3: RIGHT (L) - DASH
	]
	_btn_nodes.clear()
	for i: int in range(4):
		var pad := _ActionPadButton.new(i, KEY_GLYPHS[i], _btn_colors[i])
		pad.name = "ActionPad_%d" % i
		pad.position = positions[i]
		pad.size = Vector2(78.0, 78.0)
		pad.pad_state_changed.connect(_on_pad_state_changed)
		_diamond.add_child(pad)
		_btn_nodes.append(pad)

	set_context_mode(&"attack")


func _on_pad_state_changed(slot_idx: int, pressed: bool) -> void:
	if slot_idx < 0 or slot_idx >= 4:
		return
	var was: bool = _btn_pressed[slot_idx] != 0
	if was == pressed:
		return
	_btn_pressed[slot_idx] = 1 if pressed else 0
	_btn_nodes[slot_idx].set_visual_pressed(pressed)
	button_changed.emit(slot_idx, pressed)


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled
	if not enabled:
		reset_inputs()


func is_enabled() -> bool:
	return _enabled


func set_context_mode(mode: StringName) -> void:
	if _context_mode == mode and not _btn_nodes.is_empty():
		return
	_context_mode = mode
	var defs: Array = MODE_DEFS.get(mode, MODE_DEFS[&"attack"]) as Array
	for i: int in range(mini(4, _btn_nodes.size())):
		var d: Dictionary = defs[i]
		var col: Color = d["color"]
		_btn_colors[i] = col
		_btn_nodes[i].configure(String(d["label"]), col)


func get_context_mode() -> StringName:
	return _context_mode


func get_button_label(slot_idx: int) -> String:
	if slot_idx < 0 or slot_idx >= _btn_nodes.size():
		return ""
	return _btn_nodes[slot_idx].label_text


func set_charge_progress(slot_idx: int, ratio: float) -> void:
	for i: int in range(_btn_nodes.size()):
		_btn_nodes[i].set_charge_ratio(ratio if i == slot_idx else 0.0)


func set_button_pressed_visual(slot_idx: int, pressed: bool) -> void:
	if slot_idx < 0 or slot_idx >= _btn_nodes.size():
		return
	_btn_pressed[slot_idx] = 1 if pressed else 0
	_btn_nodes[slot_idx].set_visual_pressed(pressed)


func reset_inputs() -> void:
	if _joystick != null:
		_joystick.reset_stick()
	for i: int in range(_btn_nodes.size()):
		_btn_pressed[i] = 0
		_btn_nodes[i].set_visual_pressed(false)
		_btn_nodes[i].set_charge_ratio(0.0)


class _VirtualJoystick extends Control:
	signal move_vector_changed(vec: Vector2)

	const OUTER_RADIUS: float = 70.0
	const KNOB_RADIUS: float = 28.0
	const MAX_TRAVEL: float = 52.0

	var _active_touch_idx: int = -1
	var _dragging_mouse: bool = false
	var _stick_vec: Vector2 = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func reset_stick() -> void:
		_active_touch_idx = -1
		_dragging_mouse = false
		if _stick_vec != Vector2.ZERO:
			_stick_vec = Vector2.ZERO
			move_vector_changed.emit(Vector2.ZERO)
		queue_redraw()

	func _update_from_local(local_pos: Vector2) -> void:
		var center: Vector2 = size * 0.5
		var delta_v: Vector2 = local_pos - center
		var dist: float = delta_v.length()
		if dist < 4.0:
			_stick_vec = Vector2.ZERO
		else:
			var mag: float = clampf(dist / MAX_TRAVEL, 0.0, 1.0)
			_stick_vec = (delta_v / dist) * mag
		move_vector_changed.emit(_stick_vec)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and _active_touch_idx == -1:
				_active_touch_idx = te.index
				_update_from_local(te.position)
				accept_event()
			elif not te.pressed and te.index == _active_touch_idx:
				reset_stick()
				accept_event()
		elif event is InputEventScreenDrag:
			var de := event as InputEventScreenDrag
			if de.index == _active_touch_idx:
				_update_from_local(de.position)
				accept_event()
		elif event is InputEventMouseButton:
			var me := event as InputEventMouseButton
			if me.button_index == MOUSE_BUTTON_LEFT:
				if me.pressed:
					_dragging_mouse = true
					_update_from_local(me.position)
					accept_event()
				elif _dragging_mouse:
					reset_stick()
					accept_event()
		elif event is InputEventMouseMotion and _dragging_mouse:
			var mm := event as InputEventMouseMotion
			_update_from_local(mm.position)
			accept_event()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		# Translucent dark-slate base pad
		draw_circle(center, OUTER_RADIUS, Color(0.04, 0.07, 0.13, 0.48))
		draw_arc(center, OUTER_RADIUS, 0.0, TAU, 48, Color(0.86, 0.92, 1.0, 0.34), 2.5, true)
		# Subtle inner ring & crosshairs
		draw_arc(center, OUTER_RADIUS * 0.52, 0.0, TAU, 32, Color(0.86, 0.92, 1.0, 0.14), 1.5, true)
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + dir * 48.0, center + dir * 61.0, Color(0.92, 0.96, 1.0, 0.36), 2.5, true)
		# Thumb knob
		var knob_pos: Vector2 = center + _stick_vec * MAX_TRAVEL
		var active: bool = _stick_vec.length_squared() > 0.01 or _dragging_mouse or _active_touch_idx != -1
		draw_circle(knob_pos + Vector2(0, 2), KNOB_RADIUS, Color(0.0, 0.0, 0.0, 0.32))
		draw_circle(knob_pos, KNOB_RADIUS, Color(0.14, 0.22, 0.36, 0.82) if not active else Color(0.22, 0.58, 0.96, 0.92))
		draw_arc(knob_pos, KNOB_RADIUS, 0.0, TAU, 32, Color(0.95, 0.98, 1.0, 0.72 if active else 0.42), 2.2, true)


class _ActionPadButton extends Control:
	signal pad_state_changed(slot_idx: int, pressed: bool)

	var slot_idx: int = 0
	var key_glyph: String = ""
	var label_text: String = ""
	var accent_color: Color = Color(0.20, 0.54, 0.96, 0.90)
	var _is_pressed: bool = false
	var _charge_ratio: float = 0.0
	var _touch_idx: int = -1

	func _init(p_slot: int, p_glyph: String, p_color: Color) -> void:
		slot_idx = p_slot
		key_glyph = p_glyph
		accent_color = p_color
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func configure(p_label: String, p_color: Color) -> void:
		label_text = p_label
		accent_color = p_color
		queue_redraw()

	func set_visual_pressed(pressed: bool) -> void:
		if _is_pressed != pressed:
			_is_pressed = pressed
			queue_redraw()

	func set_charge_ratio(ratio: float) -> void:
		var clamped: float = clampf(ratio, 0.0, 1.0)
		if absf(_charge_ratio - clamped) > 0.01:
			_charge_ratio = clamped
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and _touch_idx == -1:
				_touch_idx = te.index
				pad_state_changed.emit(slot_idx, true)
				accept_event()
			elif not te.pressed and te.index == _touch_idx:
				_touch_idx = -1
				pad_state_changed.emit(slot_idx, false)
				accept_event()
		elif event is InputEventMouseButton:
			var me := event as InputEventMouseButton
			if me.button_index == MOUSE_BUTTON_LEFT:
				pad_state_changed.emit(slot_idx, me.pressed)
				accept_event()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var radius: float = minf(size.x, size.y) * 0.5 - 4.0
		var fill_alpha: float = 0.90 if _is_pressed else 0.54
		var bg_col: Color = Color(accent_color.r * 0.45, accent_color.g * 0.45, accent_color.b * 0.45, fill_alpha)
		if _is_pressed:
			bg_col = accent_color.lightened(0.12)
			bg_col.a = 0.92
		# Drop shadow
		draw_circle(center + Vector2(0, 2), radius, Color(0.0, 0.0, 0.0, 0.34))
		# Main circle body
		draw_circle(center, radius, bg_col)
		# Crisp glowing border
		var border_col: Color = Color(1.0, 1.0, 1.0, 0.95) if _is_pressed else Color(accent_color.r, accent_color.g, accent_color.b, 0.90)
		draw_arc(center, radius, 0.0, TAU, 40, border_col, 3.0 if _is_pressed else 2.4, true)
		# Charge progress arc
		if _charge_ratio > 0.01:
			var c_col: Color = Color(0.24, 0.95, 0.50, 0.96).lerp(Color(1.0, 0.78, 0.14, 0.98), minf(1.0, _charge_ratio * 1.4)) if _charge_ratio < 0.7 else Color(1.0, 0.78, 0.14, 0.98).lerp(Color(1.0, 0.22, 0.18, 1.0), (_charge_ratio - 0.7) / 0.3)
			draw_arc(center, radius + 3.0, -PI * 0.5, -PI * 0.5 + TAU * _charge_ratio, 36, c_col, 4.5, true)

		var font: Font = ThemeDB.fallback_font
		if font != null:
			# Main action label
			var f_size: int = 12 if label_text.length() >= 7 else 13
			var text_sz: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, f_size)
			var text_pos := Vector2(center.x - text_sz.x * 0.5, center.y + 1.0)
			draw_string(font, text_pos + Vector2(0, 1), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_size, Color(0, 0, 0, 0.55))
			draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_size, Color(1, 1, 1, 0.98))
			# Subtle key glyph below label
			var g_size: int = 10
			var g_sz: Vector2 = font.get_string_size(key_glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, g_size)
			var g_pos := Vector2(center.x - g_sz.x * 0.5, center.y + 17.0)
			draw_string(font, g_pos, key_glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, g_size, Color(0.86, 0.92, 1.0, 0.78))
