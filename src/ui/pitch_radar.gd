extends Control
class_name PitchRadar

## Lightweight 2D procedural pitch radar / minimap drawn with _draw().

var _ctx: MatchContext = null
var _human_player: Node3D = null
var _ball: Node3D = null
var _pitch_half := Vector2(52.5, 34.0)


func bind(match_ctx: MatchContext, human_player: Node3D, ball: Node3D, pitch_half_extents: Vector2 = Vector2(52.5, 34.0)) -> void:
	_ctx = match_ctx
	_human_player = human_player
	_ball = ball
	_pitch_half = pitch_half_extents
	queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _world_to_radar(world_pos: Vector3, rect: Rect2) -> Vector2:
	var nx: float = clampf((world_pos.x + _pitch_half.x) / maxf(1.0, _pitch_half.x * 2.0), 0.0, 1.0)
	var nz: float = clampf((world_pos.z + _pitch_half.y) / maxf(1.0, _pitch_half.y * 2.0), 0.0, 1.0)
	return Vector2(rect.position.x + nx * rect.size.x, rect.position.y + nz * rect.size.y)


func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, size)
	draw_rect(outer, Color(0.04, 0.08, 0.05, 0.72), true)
	draw_rect(outer, Color(0.85, 0.90, 0.86, 0.55), false, 1.5)

	var pad: float = 6.0
	var field := Rect2(pad, pad, maxf(10.0, size.x - pad * 2.0), maxf(10.0, size.y - pad * 2.0))
	draw_rect(field, Color(0.11, 0.34, 0.16, 0.80), true)

	var line_col := Color(0.92, 0.96, 0.92, 0.65)
	draw_rect(field, line_col, false, 1.2)
	var mid_x: float = field.position.x + field.size.x * 0.5
	var mid_y: float = field.position.y + field.size.y * 0.5
	draw_line(Vector2(mid_x, field.position.y), Vector2(mid_x, field.position.y + field.size.y), line_col, 1.0)
	draw_arc(Vector2(mid_x, mid_y), field.size.y * (9.15 / 68.0), 0.0, TAU, 24, line_col, 1.0)

	# Penalty boxes.
	var pb_w: float = field.size.x * (16.5 / 105.0)
	var pb_h: float = field.size.y * (40.32 / 68.0)
	var pb_y: float = mid_y - pb_h * 0.5
	draw_rect(Rect2(field.position.x, pb_y, pb_w, pb_h), line_col, false, 1.0)
	draw_rect(Rect2(field.position.x + field.size.x - pb_w, pb_y, pb_w, pb_h), line_col, false, 1.0)

	# Goal mouth markers.
	var gm_h: float = field.size.y * (7.32 / 68.0)
	draw_line(Vector2(field.position.x - 2.0, mid_y - gm_h * 0.5), Vector2(field.position.x - 2.0, mid_y + gm_h * 0.5), Color(0.95, 0.95, 0.95, 0.9), 2.5)
	draw_line(Vector2(field.position.x + field.size.x + 2.0, mid_y - gm_h * 0.5), Vector2(field.position.x + field.size.x + 2.0, mid_y + gm_h * 0.5), Color(0.95, 0.95, 0.95, 0.9), 2.5)

	if is_instance_valid(_ctx):
		for p: CharacterBody3D in _ctx.home_outfield:
			if is_instance_valid(p) and p.visible:
				var pt: Vector2 = _world_to_radar(p.global_position, field)
				draw_circle(pt, 3.0, Color(0.22, 0.54, 1.0, 1.0))
				if p == _human_player:
					draw_arc(pt, 5.2, 0.0, TAU, 16, Color(1.0, 0.92, 0.16, 1.0), 1.8)
		for p: CharacterBody3D in _ctx.away_outfield:
			if is_instance_valid(p) and p.visible:
				var pt: Vector2 = _world_to_radar(p.global_position, field)
				draw_circle(pt, 3.0, Color(0.95, 0.24, 0.24, 1.0))
		if is_instance_valid(_ctx.home_gk):
			draw_circle(_world_to_radar(_ctx.home_gk.global_position, field), 3.3, Color(0.96, 0.90, 0.18, 1.0))
		if is_instance_valid(_ctx.away_gk):
			draw_circle(_world_to_radar(_ctx.away_gk.global_position, field), 3.3, Color(0.16, 0.88, 0.90, 1.0))

	if is_instance_valid(_ball):
		var bp: Vector2 = _world_to_radar(_ball.global_position, field)
		draw_circle(bp, 3.4, Color(0.0, 0.0, 0.0, 0.85))
		draw_circle(bp, 2.3, Color(1.0, 1.0, 1.0, 1.0))
