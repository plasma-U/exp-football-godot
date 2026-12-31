class_name MatchMenus
extends Node

## Broadcast-style overlays & live HUD badges for exp-football-godot:
## - SetupOverlay (Pre-match mode, difficulty, half length, kits, formation, side-swap)
## - PauseOverlay (Tactics, mentality, live substitutions)
## - SummaryOverlay (Half-Time & Full-Time stats, goalscorers, MOTM)
## - Live HUD widgets: added-time pill, ADV badge, red-card dots, mentality tag,
##   shootout tracker strip, and auto-fading top-right event ticker.

signal kickoff_requested(config: Dictionary)
signal resume_requested()
signal restart_requested()
signal open_setup_requested()
signal start_second_half_requested()
signal start_penalties_requested()
signal formation_changed(formation: int)
signal mentality_changed(mentality: int)
signal substitution_requested(slot_idx: int, bench_idx: int)
signal controls_mode_changed(mobile_enabled: bool)

const KIT_PRESETS: Array[Dictionary] = [
	{
		"name": "Metro Blue",
		"jersey": Color(0.12, 0.34, 0.82, 1.0),
		"shorts": Color(0.92, 0.94, 0.98, 1.0),
		"socks": Color(0.12, 0.34, 0.82, 1.0),
	},
	{
		"name": "Crimson City",
		"jersey": Color(0.82, 0.14, 0.16, 1.0),
		"shorts": Color(0.14, 0.15, 0.18, 1.0),
		"socks": Color(0.82, 0.14, 0.16, 1.0),
	},
	{
		"name": "Emerald United",
		"jersey": Color(0.08, 0.56, 0.30, 1.0),
		"shorts": Color(0.95, 0.96, 0.94, 1.0),
		"socks": Color(0.08, 0.56, 0.30, 1.0),
	},
	{
		"name": "Solar Gold",
		"jersey": Color(0.92, 0.72, 0.10, 1.0),
		"shorts": Color(0.14, 0.16, 0.22, 1.0),
		"socks": Color(0.92, 0.72, 0.10, 1.0),
	},
	{
		"name": "Obsidian FC",
		"jersey": Color(0.16, 0.18, 0.22, 1.0),
		"shorts": Color(0.12, 0.13, 0.16, 1.0),
		"socks": Color(0.86, 0.24, 0.20, 1.0),
	},
	{
		"name": "Arctic White",
		"jersey": Color(0.92, 0.94, 0.96, 1.0),
		"shorts": Color(0.15, 0.24, 0.45, 1.0),
		"socks": Color(0.92, 0.94, 0.96, 1.0),
	},
]

const FORMATION_IDS: Array[int] = [
	FormationData.FormationType.ELEVEN_442,
	FormationData.FormationType.ELEVEN_433,
	FormationData.FormationType.ELEVEN_4231,
	FormationData.FormationType.ELEVEN_352,
]
const FORMATION_LABELS: Array[String] = ["4-4-2", "4-3-3", "4-2-3-1", "3-5-2"]
const MODE_LABELS: Array[String] = ["Quick Match", "Cup Final (Penalties)", "Penalty Shootout"]
const DIFF_LABELS: Array[String] = ["Amateur", "Professional", "World Class"]
const HALF_LEN_LABELS: Array[String] = ["2 Min", "3 Min", "5 Min"]
const HALF_LEN_SECS: Array[float] = [120.0, 180.0, 300.0]

var _hud: Node = null

## Selected Pre-Match Setup state
var sel_mode: int = 0            # 0=Quick, 1=Cup Final, 2=Shootout
var sel_diff: int = 1            # 0=Amateur, 1=Pro, 2=World Class
var sel_half_len_idx: int = 1    # 1=3 Min (180s)
var sel_home_kit: int = 0
var sel_away_kit: int = 1
var sel_formation_idx: int = 0
var sel_side_swap: bool = true
var sel_mobile_controls: bool = false

## Live overlays
var _setup_overlay: Control = null
var _pause_overlay: Control = null
var _summary_overlay: Control = null

## Live HUD extras
var _added_time_pill: Label = null
var _adv_badge: Label = null
var _mentality_badge: Label = null
var _home_red_dots: HBoxContainer = null
var _away_red_dots: HBoxContainer = null
var _ticker_panel: PanelContainer = null
var _ticker_label: Label = null
var _ticker_timer: float = 0.0
var _shootout_strip: PanelContainer = null
var _shootout_home_dots: HBoxContainer = null
var _shootout_away_dots: HBoxContainer = null
var _shootout_title: Label = null
var _shootout_score_lbl: Label = null
var _shootout_hint_lbl: Label = null

## Pause UI state
var _pause_subs_remaining_lbl: Label = null
var _pause_active_box: VBoxContainer = null
var _pause_bench_box: VBoxContainer = null
var _pause_form_btns: Array[Button] = []
var _pause_ment_btns: Array[Button] = []
var _selected_active_slot: int = -1
var _selected_bench_idx: int = -1
var _last_pause_data: Dictionary = {}

## Summary UI dynamic containers
var _sum_title: Label = null
var _sum_score: Label = null
var _sum_scorers: Label = null
var _sum_stats_box: VBoxContainer = null
var _sum_motm_lbl: Label = null
var _sum_btns_row: HBoxContainer = null

## Setup option buttons for highlighting
var _setup_mode_btns: Array[Button] = []
var _setup_diff_btns: Array[Button] = []
var _setup_len_btns: Array[Button] = []
var _setup_form_btns: Array[Button] = []
var _setup_home_kit_btns: Array[Button] = []
var _setup_away_kit_btns: Array[Button] = []
var _setup_swap_btn: Button = null
var _setup_ctrl_btns: Array[Button] = []
var _pause_ctrl_btns: Array[Button] = []


func bind_hud(hud: Node) -> void:
	_hud = hud
	if _hud == null:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_live_hud_widgets()
	_build_setup_overlay()
	_build_pause_overlay()
	_build_summary_overlay()
	_refresh_setup_highlights()


func _process(delta: float) -> void:
	if _ticker_timer > 0.0 and _ticker_panel != null:
		_ticker_timer -= delta
		if _ticker_timer <= 0.45:
			_ticker_panel.modulate.a = clampf(_ticker_timer / 0.45, 0.0, 1.0)
		if _ticker_timer <= 0.0:
			_ticker_panel.visible = false
			_ticker_panel.modulate.a = 1.0


func _make_glass_style(bg: Color, border: Color, border_w: int = 1, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb


func _make_pill_label(text: String, bg: Color, fg: Color, font_size: int = 12) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", fg)
	var sb := _make_glass_style(bg, Color(1, 1, 1, 0.18), 1, 4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	lbl.add_theme_stylebox_override("normal", sb)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_choice_btn(text: String, min_w: float = 92.0, min_h: float = 32.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_NONE
	_style_choice_btn(b, false)
	return b


func _style_choice_btn(b: Button, selected: bool, accent: Color = Color(0.18, 0.56, 0.96, 1.0)) -> void:
	var n := _make_glass_style(
		accent if selected else Color(0.10, 0.14, 0.21, 0.92),
		Color(0.92, 0.96, 1.0, 0.85) if selected else Color(0.45, 0.56, 0.72, 0.35),
		2 if selected else 1,
		6
	)
	var h := _make_glass_style(
		accent.lightened(0.12) if selected else Color(0.16, 0.22, 0.32, 0.95),
		Color(1, 1, 1, 0.65),
		1,
		6
	)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 1) if selected else Color(0.84, 0.89, 0.95, 1))


func _build_live_hud_widgets() -> void:
	# Added time pill (+N') next to scoreboard
	_added_time_pill = _make_pill_label("+1'", Color(0.08, 0.58, 0.28, 0.94), Color(1, 1, 1, 1), 13)
	_added_time_pill.name = "AddedTimePill"
	_added_time_pill.position = Vector2(286, 18)
	_added_time_pill.size = Vector2(46, 26)
	_added_time_pill.visible = false
	_hud.add_child(_added_time_pill)

	# ADV Advantage badge below scoreboard
	_adv_badge = _make_pill_label("ADV", Color(0.96, 0.76, 0.10, 0.95), Color(0.06, 0.08, 0.12, 1.0), 12)
	_adv_badge.name = "AdvantageBadge"
	_adv_badge.position = Vector2(18, 78)
	_adv_badge.size = Vector2(54, 22)
	_adv_badge.visible = false
	_hud.add_child(_adv_badge)

	# Mentality tag (DEF / BAL / ATT) next to ADV
	_mentality_badge = _make_pill_label("BAL", Color(0.10, 0.14, 0.22, 0.88), Color(0.82, 0.90, 1.0, 1.0), 11)
	_mentality_badge.name = "MentalityBadge"
	_mentality_badge.position = Vector2(286, 48)
	_mentality_badge.size = Vector2(46, 22)
	_hud.add_child(_mentality_badge)

	# Red-card dots under Home / Away edges of scoreboard
	_home_red_dots = HBoxContainer.new()
	_home_red_dots.name = "HomeRedDots"
	_home_red_dots.position = Vector2(24, 78)
	_home_red_dots.add_theme_constant_override("separation", 4)
	_home_red_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_home_red_dots)

	_away_red_dots = HBoxContainer.new()
	_away_red_dots.name = "AwayRedDots"
	_away_red_dots.position = Vector2(262, 78)
	_away_red_dots.add_theme_constant_override("separation", 4)
	_away_red_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_away_red_dots)

	# Top-right auto-fading Event Ticker card
	_ticker_panel = PanelContainer.new()
	_ticker_panel.name = "EventTicker"
	_ticker_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_ticker_panel.offset_left = -300
	_ticker_panel.offset_right = -18
	_ticker_panel.offset_top = 14
	_ticker_panel.offset_bottom = 60
	_ticker_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.05, 0.08, 0.13, 0.90), Color(0.96, 0.78, 0.18, 0.75), 2, 6))
	_ticker_panel.visible = false
	_ticker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_label = Label.new()
	_ticker_label.add_theme_font_size_override("font_size", 13)
	_ticker_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	_ticker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ticker_label.custom_minimum_size = Vector2(260, 32)
	_ticker_panel.add_child(_ticker_label)
	_hud.add_child(_ticker_panel)

	# Penalty Shootout Dot Tracker strip (top center)
	_shootout_strip = PanelContainer.new()
	_shootout_strip.name = "ShootoutTracker"
	_shootout_strip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_shootout_strip.offset_left = -215
	_shootout_strip.offset_right = 215
	_shootout_strip.offset_top = 14
	_shootout_strip.offset_bottom = 92
	_shootout_strip.add_theme_stylebox_override("panel", _make_glass_style(Color(0.04, 0.07, 0.12, 0.92), Color(0.94, 0.76, 0.22, 0.70), 2, 8))
	_shootout_strip.visible = false
	_shootout_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var svb := VBoxContainer.new()
	svb.alignment = BoxContainer.ALIGNMENT_CENTER
	svb.add_theme_constant_override("separation", 4)
	_shootout_title = Label.new()
	_shootout_title.text = "PENALTY SHOOTOUT"
	_shootout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shootout_title.add_theme_font_size_override("font_size", 11)
	_shootout_title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.24, 1.0))
	svb.add_child(_shootout_title)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var h_lbl := Label.new()
	h_lbl.text = "HOME"
	h_lbl.add_theme_font_size_override("font_size", 12)
	h_lbl.add_theme_color_override("font_color", Color(0.45, 0.74, 1.0, 1.0))
	row.add_child(h_lbl)
	_shootout_home_dots = HBoxContainer.new()
	_shootout_home_dots.add_theme_constant_override("separation", 5)
	row.add_child(_shootout_home_dots)

	_shootout_score_lbl = Label.new()
	_shootout_score_lbl.text = "0 - 0"
	_shootout_score_lbl.add_theme_font_size_override("font_size", 16)
	_shootout_score_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	row.add_child(_shootout_score_lbl)

	_shootout_away_dots = HBoxContainer.new()
	_shootout_away_dots.add_theme_constant_override("separation", 5)
	row.add_child(_shootout_away_dots)
	var a_lbl := Label.new()
	a_lbl.text = "AWAY"
	a_lbl.add_theme_font_size_override("font_size", 12)
	a_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45, 1.0))
	row.add_child(a_lbl)
	svb.add_child(row)

	_shootout_hint_lbl = Label.new()
	_shootout_hint_lbl.text = "SHOOT: Aim + LMB"
	_shootout_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shootout_hint_lbl.add_theme_font_size_override("font_size", 11)
	_shootout_hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 0.90))
	svb.add_child(_shootout_hint_lbl)
	_shootout_strip.add_child(svb)
	_hud.add_child(_shootout_strip)


func _build_setup_overlay() -> void:
	_setup_overlay = ColorRect.new()
	_setup_overlay.name = "SetupOverlay"
	_setup_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_overlay.color = Color(0.02, 0.04, 0.08, 0.72)
	_setup_overlay.visible = false
	_setup_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.add_child(_setup_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 535)
	var csb := _make_glass_style(Color(0.05, 0.08, 0.14, 0.95), Color(0.32, 0.62, 1.0, 0.55), 2, 12)
	csb.content_margin_left = 26
	csb.content_margin_right = 26
	csb.content_margin_top = 20
	csb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", csb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "MATCH SETUP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0, 1.0))
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Configure mode, difficulty, team kits, and tactics"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.78, 0.92, 1.0))
	vb.add_child(subtitle)

	# Match Mode row
	_setup_mode_btns.clear()
	var mode_row := _add_labeled_row(vb, "MODE")
	for i: int in range(MODE_LABELS.size()):
		var b := _make_choice_btn(MODE_LABELS[i], 155.0, 34.0)
		b.pressed.connect(func() -> void:
			sel_mode = i
			_refresh_setup_highlights()
		)
		mode_row.add_child(b)
		_setup_mode_btns.append(b)

	# AI Difficulty row
	_setup_diff_btns.clear()
	var diff_row := _add_labeled_row(vb, "DIFFICULTY")
	for i: int in range(DIFF_LABELS.size()):
		var b := _make_choice_btn(DIFF_LABELS[i], 130.0, 32.0)
		b.pressed.connect(func() -> void:
			sel_diff = i
			_refresh_setup_highlights()
		)
		diff_row.add_child(b)
		_setup_diff_btns.append(b)

	# Half Length row
	_setup_len_btns.clear()
	var len_row := _add_labeled_row(vb, "HALF LENGTH")
	for i: int in range(HALF_LEN_LABELS.size()):
		var b := _make_choice_btn(HALF_LEN_LABELS[i], 96.0, 32.0)
		b.pressed.connect(func() -> void:
			sel_half_len_idx = i
			_refresh_setup_highlights()
		)
		len_row.add_child(b)
		_setup_len_btns.append(b)

	# Formation row
	_setup_form_btns.clear()
	var form_row := _add_labeled_row(vb, "FORMATION")
	for i: int in range(FORMATION_LABELS.size()):
		var b := _make_choice_btn(FORMATION_LABELS[i], 92.0, 32.0)
		b.pressed.connect(func() -> void:
			sel_formation_idx = i
			_refresh_setup_highlights()
		)
		form_row.add_child(b)
		_setup_form_btns.append(b)

	# Home Kit row
	_setup_home_kit_btns.clear()
	var hk_row := _add_labeled_row(vb, "HOME KIT")
	for i: int in range(KIT_PRESETS.size()):
		var kp: Dictionary = KIT_PRESETS[i]
		var b := _make_choice_btn(String(kp["name"]).split(" ")[0], 78.0, 30.0)
		b.pressed.connect(func() -> void:
			sel_home_kit = i
			_refresh_setup_highlights()
		)
		hk_row.add_child(b)
		_setup_home_kit_btns.append(b)

	# Away Kit row
	_setup_away_kit_btns.clear()
	var ak_row := _add_labeled_row(vb, "AWAY KIT")
	for i: int in range(KIT_PRESETS.size()):
		var kp: Dictionary = KIT_PRESETS[i]
		var b := _make_choice_btn(String(kp["name"]).split(" ")[0], 78.0, 30.0)
		b.pressed.connect(func() -> void:
			sel_away_kit = i
			_refresh_setup_highlights()
		)
		ak_row.add_child(b)
		_setup_away_kit_btns.append(b)

	# 2nd Half Side Swap row
	var swap_row := _add_labeled_row(vb, "SIDE SWAP")
	_setup_swap_btn = _make_choice_btn("2nd Half Swap: ON", 190.0, 32.0)
	_setup_swap_btn.pressed.connect(func() -> void:
		sel_side_swap = not sel_side_swap
		_refresh_setup_highlights()
	)
	swap_row.add_child(_setup_swap_btn)

	# Controls row
	_setup_ctrl_btns.clear()
	var ctrl_row := _add_labeled_row(vb, "CONTROLS")
	var ctrl_labels: Array[String] = ["Classic (Mouse+KB)", "4-Button Mobile"]
	for i: int in range(ctrl_labels.size()):
		var cb := _make_choice_btn(ctrl_labels[i], 175.0, 32.0)
		cb.pressed.connect(func() -> void:
			sel_mobile_controls = (i == 1)
			_refresh_setup_highlights()
		)
		ctrl_row.add_child(cb)
		_setup_ctrl_btns.append(cb)

	# Kickoff button
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vb.add_child(spacer)

	var kickoff_btn := Button.new()
	kickoff_btn.text = "KICK OFF"
	kickoff_btn.custom_minimum_size = Vector2(260, 46)
	kickoff_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	kickoff_btn.add_theme_font_size_override("font_size", 18)
	kickoff_btn.focus_mode = Control.FOCUS_NONE
	_style_choice_btn(kickoff_btn, true, Color(0.10, 0.64, 0.30, 1.0))
	kickoff_btn.pressed.connect(func() -> void:
		kickoff_requested.emit(get_setup_config())
	)
	vb.add_child(kickoff_btn)


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.02, 0.04, 0.08, 0.74)
	_pause_overlay.visible = false
	_pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820, 580)
	var csb := _make_glass_style(Color(0.05, 0.08, 0.14, 0.96), Color(0.45, 0.68, 1.0, 0.48), 2, 12)
	csb.content_margin_left = 22
	csb.content_margin_right = 22
	csb.content_margin_top = 18
	csb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", csb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var title := Label.new()
	title.text = "PAUSED  —  TACTICS & SUBSTITUTIONS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	vb.add_child(title)

	# Formation row
	_pause_form_btns.clear()
	var f_row := _add_labeled_row(vb, "FORMATION")
	for i: int in range(FORMATION_LABELS.size()):
		var b := _make_choice_btn(FORMATION_LABELS[i], 88.0, 30.0)
		b.pressed.connect(func() -> void:
			formation_changed.emit(FORMATION_IDS[i])
		)
		f_row.add_child(b)
		_pause_form_btns.append(b)

	# Mentality row
	_pause_ment_btns.clear()
	var m_labels: Array[String] = ["Defensive (F5)", "Balanced (F6)", "Attacking (F7)"]
	var m_vals: Array[int] = [-1, 0, 1]
	var m_row := _add_labeled_row(vb, "MENTALITY")
	for i: int in range(m_labels.size()):
		var b := _make_choice_btn(m_labels[i], 130.0, 30.0)
		b.pressed.connect(func() -> void:
			mentality_changed.emit(m_vals[i])
		)
		m_row.add_child(b)
		_pause_ment_btns.append(b)

	# Controls Mode row
	_pause_ctrl_btns.clear()
	var c_labels: Array[String] = ["Classic (Mouse+KB)", "4-Button Mobile (F9)"]
	var c_row := _add_labeled_row(vb, "CONTROLS")
	for i: int in range(c_labels.size()):
		var cb := _make_choice_btn(c_labels[i], 175.0, 28.0)
		cb.pressed.connect(func() -> void:
			controls_mode_changed.emit(i == 1)
		)
		c_row.add_child(cb)
		_pause_ctrl_btns.append(cb)

	# Substitutions Header
	_pause_subs_remaining_lbl = Label.new()
	_pause_subs_remaining_lbl.text = "SUBSTITUTIONS  —  5 Remaining (Select On-Pitch Player, then Bench Player)"
	_pause_subs_remaining_lbl.add_theme_font_size_override("font_size", 13)
	_pause_subs_remaining_lbl.add_theme_color_override("font_color", Color(0.96, 0.80, 0.24, 1.0))
	vb.add_child(_pause_subs_remaining_lbl)

	var sub_cols := HBoxContainer.new()
	sub_cols.add_theme_constant_override("separation", 18)
	sub_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sub_cols)

	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.08, 0.11, 0.18, 0.85), Color(0.4, 0.55, 0.8, 0.28), 1, 6))
	var l_scroll := ScrollContainer.new()
	l_scroll.custom_minimum_size = Vector2(360, 304)
	_pause_active_box = VBoxContainer.new()
	_pause_active_box.add_theme_constant_override("separation", 3)
	_pause_active_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_scroll.add_child(_pause_active_box)
	left_panel.add_child(l_scroll)
	sub_cols.add_child(left_panel)

	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.08, 0.11, 0.18, 0.85), Color(0.4, 0.55, 0.8, 0.28), 1, 6))
	var r_vb := VBoxContainer.new()
	r_vb.add_theme_constant_override("separation", 6)
	var b_hdr := Label.new()
	b_hdr.text = "BENCH (FRESH 100%)"
	b_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_hdr.add_theme_font_size_override("font_size", 12)
	b_hdr.add_theme_color_override("font_color", Color(0.55, 0.90, 0.65, 1.0))
	r_vb.add_child(b_hdr)
	_pause_bench_box = VBoxContainer.new()
	_pause_bench_box.add_theme_constant_override("separation", 6)
	r_vb.add_child(_pause_bench_box)
	right_panel.add_child(r_vb)
	sub_cols.add_child(right_panel)

	# Action buttons row
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	var resume_b := _make_choice_btn("Resume Match", 160.0, 38.0)
	_style_choice_btn(resume_b, true, Color(0.10, 0.62, 0.30, 1.0))
	resume_b.pressed.connect(func() -> void: resume_requested.emit())
	btn_row.add_child(resume_b)

	var restart_b := _make_choice_btn("Restart Match", 150.0, 38.0)
	restart_b.pressed.connect(func() -> void: restart_requested.emit())
	btn_row.add_child(restart_b)

	var setup_b := _make_choice_btn("Match Setup", 150.0, 38.0)
	setup_b.pressed.connect(func() -> void: open_setup_requested.emit())
	btn_row.add_child(setup_b)
	vb.add_child(btn_row)


func _build_summary_overlay() -> void:
	_summary_overlay = ColorRect.new()
	_summary_overlay.name = "SummaryOverlay"
	_summary_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_summary_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
	_summary_overlay.visible = false
	_summary_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.add_child(_summary_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_summary_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 500)
	var csb := _make_glass_style(Color(0.05, 0.08, 0.14, 0.96), Color(0.92, 0.76, 0.22, 0.65), 2, 12)
	csb.content_margin_left = 24
	csb.content_margin_right = 24
	csb.content_margin_top = 18
	csb.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", csb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_sum_title = Label.new()
	_sum_title.text = "FULL TIME"
	_sum_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum_title.add_theme_font_size_override("font_size", 22)
	_sum_title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.24, 1.0))
	vb.add_child(_sum_title)

	_sum_score = Label.new()
	_sum_score.text = "HOME  0 - 0  AWAY"
	_sum_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum_score.add_theme_font_size_override("font_size", 28)
	_sum_score.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	vb.add_child(_sum_score)

	_sum_scorers = Label.new()
	_sum_scorers.text = ""
	_sum_scorers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum_scorers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sum_scorers.add_theme_font_size_override("font_size", 12)
	_sum_scorers.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96, 1.0))
	vb.add_child(_sum_scorers)

	_sum_stats_box = VBoxContainer.new()
	_sum_stats_box.add_theme_constant_override("separation", 6)
	_sum_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_sum_stats_box)

	var motm_panel := PanelContainer.new()
	motm_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.18, 0.14, 0.04, 0.90), Color(0.96, 0.78, 0.22, 0.85), 1, 6))
	_sum_motm_lbl = Label.new()
	_sum_motm_lbl.text = "MOTM: -"
	_sum_motm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum_motm_lbl.add_theme_font_size_override("font_size", 13)
	_sum_motm_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36, 1.0))
	motm_panel.add_child(_sum_motm_lbl)
	vb.add_child(motm_panel)

	_sum_btns_row = HBoxContainer.new()
	_sum_btns_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sum_btns_row.add_theme_constant_override("separation", 12)
	vb.add_child(_sum_btns_row)


func _add_labeled_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(110, 0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.70, 0.80, 0.94, 1.0))
	row.add_child(lbl)
	parent.add_child(row)
	return row


func _refresh_setup_highlights() -> void:
	for i: int in range(_setup_mode_btns.size()):
		_style_choice_btn(_setup_mode_btns[i], i == sel_mode)
	for i: int in range(_setup_diff_btns.size()):
		_style_choice_btn(_setup_diff_btns[i], i == sel_diff)
	for i: int in range(_setup_len_btns.size()):
		_style_choice_btn(_setup_len_btns[i], i == sel_half_len_idx)
	for i: int in range(_setup_form_btns.size()):
		_style_choice_btn(_setup_form_btns[i], i == sel_formation_idx)
	for i: int in range(_setup_home_kit_btns.size()):
		_style_choice_btn(_setup_home_kit_btns[i], i == sel_home_kit, KIT_PRESETS[i]["jersey"])
	for i: int in range(_setup_away_kit_btns.size()):
		_style_choice_btn(_setup_away_kit_btns[i], i == sel_away_kit, KIT_PRESETS[i]["jersey"])
	if _setup_swap_btn != null:
		_setup_swap_btn.text = "2nd Half Swap: %s" % ("ON" if sel_side_swap else "OFF")
		_style_choice_btn(_setup_swap_btn, sel_side_swap)
	for i: int in range(_setup_ctrl_btns.size()):
		_style_choice_btn(_setup_ctrl_btns[i], (i == 1) == sel_mobile_controls)


func get_setup_config() -> Dictionary:
	return {
		"mode": sel_mode,
		"difficulty": sel_diff,
		"half_duration_sec": HALF_LEN_SECS[clampi(sel_half_len_idx, 0, HALF_LEN_SECS.size() - 1)],
		"home_kit": KIT_PRESETS[clampi(sel_home_kit, 0, KIT_PRESETS.size() - 1)],
		"away_kit": KIT_PRESETS[clampi(sel_away_kit, 0, KIT_PRESETS.size() - 1)],
		"formation": FORMATION_IDS[clampi(sel_formation_idx, 0, FORMATION_IDS.size() - 1)],
		"side_swap": sel_side_swap,
		"mobile_controls": sel_mobile_controls,
	}


func show_setup(visible_state: bool) -> void:
	if _setup_overlay != null:
		_setup_overlay.visible = visible_state
		if visible_state:
			hide_pause()
			hide_summary()
			_refresh_setup_highlights()


func is_setup_visible() -> bool:
	return _setup_overlay != null and _setup_overlay.visible


func show_pause(data: Dictionary) -> void:
	_last_pause_data = data
	if _pause_overlay == null:
		return
	_pause_overlay.visible = true
	hide_summary()
	var cur_form: int = int(data.get("formation", FormationData.FormationType.ELEVEN_442))
	var cur_ment: int = int(data.get("mentality", 0))
	var subs_left: int = int(data.get("subs_remaining", 5))
	for i: int in range(_pause_form_btns.size()):
		_style_choice_btn(_pause_form_btns[i], FORMATION_IDS[i] == cur_form)
	var m_vals: Array[int] = [-1, 0, 1]
	for i: int in range(_pause_ment_btns.size()):
		_style_choice_btn(_pause_ment_btns[i], m_vals[i] == cur_ment)
	var mob_on: bool = bool(data.get("mobile_controls", false))
	for i: int in range(_pause_ctrl_btns.size()):
		_style_choice_btn(_pause_ctrl_btns[i], (i == 1) == mob_on)
	if _pause_subs_remaining_lbl != null:
		_pause_subs_remaining_lbl.text = "SUBSTITUTIONS  —  %d Remaining (Pick Active + Bench)" % subs_left
	_rebuild_sub_lists(data.get("active_players", []), data.get("bench_players", []), subs_left)


func _rebuild_sub_lists(active_list: Array, bench_list: Array, subs_left: int) -> void:
	if _pause_active_box != null:
		for c in _pause_active_box.get_children():
			c.queue_free()
		for entry in active_list:
			var d: Dictionary = entry
			var slot_i: int = int(d.get("slot", 0))
			var num: int = int(d.get("number", 0))
			var pname: String = String(d.get("name", ""))
			var role: String = String(d.get("role", ""))
			var sta_pct: int = int(round(float(d.get("stamina", 1.0)) * 100.0))
			var y_cnt: int = int(d.get("yellow", 0))
			var is_red: bool = bool(d.get("red", false))
			var card_tag: String = " [R]" if is_red else (" [Y]" if y_cnt > 0 else "")
			var btn := _make_choice_btn("#%d %s  (%s)  STA %d%%%s" % [num, pname, role, sta_pct, card_tag], 330.0, 26.0)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.disabled = is_red or subs_left <= 0
			_style_choice_btn(btn, slot_i == _selected_active_slot, Color(0.18, 0.56, 0.96, 1.0))
			btn.pressed.connect(func() -> void:
				_selected_active_slot = slot_i
				if _selected_bench_idx >= 0 and subs_left > 0:
					var bi := _selected_bench_idx
					_selected_active_slot = -1
					_selected_bench_idx = -1
					substitution_requested.emit(slot_i, bi)
				else:
					_rebuild_sub_lists(active_list, bench_list, subs_left)
			)
			_pause_active_box.add_child(btn)

	if _pause_bench_box != null:
		for c in _pause_bench_box.get_children():
			c.queue_free()
		for bi: int in range(bench_list.size()):
			var bd: Dictionary = bench_list[bi]
			var used: bool = bool(bd.get("used", false))
			var bnum: int = int(bd.get("number", 12 + bi))
			var bname: String = String(bd.get("name", "SUB"))
			var brole: String = String(bd.get("role", "SUB"))
			var btn := _make_choice_btn("#%d %s  (%s)%s" % [bnum, bname, brole, "  [USED]" if used else "  100%"], 330.0, 34.0)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.disabled = used or subs_left <= 0
			_style_choice_btn(btn, bi == _selected_bench_idx, Color(0.10, 0.62, 0.30, 1.0))
			btn.pressed.connect(func() -> void:
				_selected_bench_idx = bi
				if _selected_active_slot >= 0 and subs_left > 0:
					var sl := _selected_active_slot
					_selected_active_slot = -1
					_selected_bench_idx = -1
					substitution_requested.emit(sl, bi)
				else:
					_rebuild_sub_lists(active_list, bench_list, subs_left)
			)
			_pause_bench_box.add_child(btn)


func hide_pause() -> void:
	_selected_active_slot = -1
	_selected_bench_idx = -1
	if _pause_overlay != null:
		_pause_overlay.visible = false


func is_pause_visible() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


func show_summary(title_text: String, home_score: int, away_score: int, summary: Dictionary, is_full_time: bool, can_go_penalties: bool, shootout_winner: int = -1) -> void:
	if _summary_overlay == null:
		return
	hide_pause()
	_summary_overlay.visible = true
	_sum_title.text = title_text
	if shootout_winner >= 0:
		_sum_score.text = "HOME %d - %d AWAY   (%s WINS ON PENS)" % [home_score, away_score, "HOME" if shootout_winner == 0 else "AWAY"]
	else:
		_sum_score.text = "HOME  %d - %d  AWAY" % [home_score, away_score]

	# Goalscorers line
	var goals: Array = summary.get("goals", [])
	if goals.is_empty():
		_sum_scorers.text = "No goals scored yet"
	else:
		var h_parts: Array[String] = []
		var a_parts: Array[String] = []
		for g in goals:
			var gd: Dictionary = g
			var suffix: String = " (P)" if bool(gd.get("is_penalty", false)) else (" (OG)" if bool(gd.get("is_own_goal", false)) else "")
			var entry: String = "%s %d'%s" % [String(gd.get("scorer", "")), int(gd.get("minute", 1)), suffix]
			if int(gd.get("team", 0)) == 0:
				h_parts.append(entry)
			else:
				a_parts.append(entry)
		_sum_scorers.text = "HOME: %s   |   AWAY: %s" % [
			", ".join(h_parts) if not h_parts.is_empty() else "-",
			", ".join(a_parts) if not a_parts.is_empty() else "-",
		]

	# Stats rows with proportional dual bars
	for c in _sum_stats_box.get_children():
		c.queue_free()
	var rows: Array[Array] = [
		["POSSESSION", summary.get("possession", [50, 50]), "%"],
		["SHOTS", summary.get("shots", [0, 0]), ""],
		["ON TARGET", summary.get("shots_on_target", [0, 0]), ""],
		["PASS ACCURACY", summary.get("pass_pct", [0, 0]), "%"],
		["SAVES", summary.get("saves", [0, 0]), ""],
		["TACKLES", summary.get("tackles", [0, 0]), ""],
		["FOULS", summary.get("fouls", [0, 0]), ""],
		["YELLOW CARDS", summary.get("yellow_cards", [0, 0]), ""],
		["RED CARDS", summary.get("red_cards", [0, 0]), ""],
		["CORNERS", summary.get("corners", [0, 0]), ""],
		["OFFSIDES", summary.get("offsides", [0, 0]), ""],
	]
	for r in rows:
		var lbl_name: String = r[0]
		var vals: Array = r[1]
		var unit: String = r[2]
		var hv: int = int(vals[0])
		var av: int = int(vals[1])
		_sum_stats_box.add_child(_make_stat_bar_row(lbl_name, hv, av, unit))

	var motm: Dictionary = summary.get("motm", {})
	var m_team: String = "HOME" if int(motm.get("team", 0)) == 0 else "AWAY"
	_sum_motm_lbl.text = "MAN OF THE MATCH:  #%d %s (%s)  —  Rating %.1f" % [
		int(motm.get("number", 10)),
		String(motm.get("name", "Player")),
		m_team,
		float(motm.get("rating", 6.0)),
	]

	for c in _sum_btns_row.get_children():
		c.queue_free()
	if not is_full_time:
		var b_2h := _make_choice_btn("Start 2nd Half", 160.0, 38.0)
		_style_choice_btn(b_2h, true, Color(0.10, 0.62, 0.30, 1.0))
		b_2h.pressed.connect(func() -> void: start_second_half_requested.emit())
		_sum_btns_row.add_child(b_2h)
		var b_tac := _make_choice_btn("Tactics & Subs", 150.0, 38.0)
		b_tac.pressed.connect(func() -> void:
			hide_summary()
			show_pause(_last_pause_data)
		)
		_sum_btns_row.add_child(b_tac)
	else:
		if can_go_penalties:
			var b_pen := _make_choice_btn("Go to Penalties", 170.0, 38.0)
			_style_choice_btn(b_pen, true, Color(0.90, 0.62, 0.08, 1.0))
			b_pen.pressed.connect(func() -> void: start_penalties_requested.emit())
			_sum_btns_row.add_child(b_pen)
		var b_re := _make_choice_btn("Rematch", 140.0, 38.0)
		_style_choice_btn(b_re, true, Color(0.10, 0.62, 0.30, 1.0))
		b_re.pressed.connect(func() -> void: restart_requested.emit())
		_sum_btns_row.add_child(b_re)
		var b_st := _make_choice_btn("New Match Setup", 160.0, 38.0)
		b_st.pressed.connect(func() -> void: open_setup_requested.emit())
		_sum_btns_row.add_child(b_st)


func _make_stat_bar_row(label_text: String, hv: int, av: int, unit: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var hl := Label.new()
	hl.text = "%d%s" % [hv, unit]
	hl.custom_minimum_size = Vector2(46, 0)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hl.add_theme_font_size_override("font_size", 12)
	row.add_child(hl)

	var max_v: float = maxf(1.0, float(maxi(hv, av)))
	var h_fill_ratio: float = clampf(float(hv) / max_v, 0.0, 1.0)
	var a_fill_ratio: float = clampf(float(av) / max_v, 0.0, 1.0)

	# Home bar (right-aligned toward center label)
	var h_track := Control.new()
	h_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_track.custom_minimum_size = Vector2(140, 10)
	var h_bg := ColorRect.new()
	h_bg.color = Color(0.14, 0.18, 0.25, 0.72)
	h_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	h_track.add_child(h_bg)
	if hv > 0:
		var h_bar := ColorRect.new()
		h_bar.color = Color(0.20, 0.54, 0.96, 0.95)
		h_bar.anchor_left = 1.0 - h_fill_ratio
		h_bar.anchor_right = 1.0
		h_bar.anchor_top = 0.0
		h_bar.anchor_bottom = 1.0
		h_track.add_child(h_bar)
	row.add_child(h_track)

	var title := Label.new()
	title.text = label_text
	title.custom_minimum_size = Vector2(130, 0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94, 1.0))
	row.add_child(title)

	# Away bar (left-aligned outward from center label)
	var a_track := Control.new()
	a_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_track.custom_minimum_size = Vector2(140, 10)
	var a_bg := ColorRect.new()
	a_bg.color = Color(0.14, 0.18, 0.25, 0.72)
	a_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	a_track.add_child(a_bg)
	if av > 0:
		var a_bar := ColorRect.new()
		a_bar.color = Color(0.92, 0.24, 0.26, 0.95)
		a_bar.anchor_left = 0.0
		a_bar.anchor_right = a_fill_ratio
		a_bar.anchor_top = 0.0
		a_bar.anchor_bottom = 1.0
		a_track.add_child(a_bar)
	row.add_child(a_track)

	var al := Label.new()
	al.text = "%d%s" % [av, unit]
	al.custom_minimum_size = Vector2(46, 0)
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	al.add_theme_font_size_override("font_size", 12)
	row.add_child(al)
	return row


func hide_summary() -> void:
	if _summary_overlay != null:
		_summary_overlay.visible = false


func is_summary_visible() -> bool:
	return _summary_overlay != null and _summary_overlay.visible


func update_live_badges(added_mins: int, adv_active: bool, mentality_tag: String, home_reds: int, away_reds: int) -> void:
	if _added_time_pill != null:
		_added_time_pill.visible = (added_mins > 0)
		if added_mins > 0:
			_added_time_pill.text = "+%d'" % added_mins
	if _adv_badge != null:
		_adv_badge.visible = adv_active
	if _mentality_badge != null:
		_mentality_badge.text = mentality_tag
		var mc: Color = Color(0.18, 0.42, 0.84, 0.9) if mentality_tag == "DEF" else (Color(0.82, 0.24, 0.20, 0.9) if mentality_tag == "ATT" else Color(0.10, 0.14, 0.22, 0.88))
		_mentality_badge.add_theme_stylebox_override("normal", _make_glass_style(mc, Color(1, 1, 1, 0.22), 1, 4))
	_sync_red_dots(_home_red_dots, home_reds)
	_sync_red_dots(_away_red_dots, away_reds)


func _sync_red_dots(container: HBoxContainer, count: int) -> void:
	if container == null:
		return
	if container.get_child_count() == count:
		return
	for c in container.get_children():
		c.queue_free()
	for _i: int in range(mini(count, 4)):
		var r := ColorRect.new()
		r.color = Color(0.95, 0.14, 0.16, 1.0)
		r.custom_minimum_size = Vector2(9, 13)
		container.add_child(r)


func show_ticker(text: String, border_color: Color = Color(0.96, 0.78, 0.18, 0.85), duration: float = 3.2) -> void:
	if _ticker_panel == null or _ticker_label == null:
		return
	_ticker_label.text = text
	_ticker_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.05, 0.08, 0.13, 0.92), border_color, 2, 6))
	_ticker_panel.visible = true
	_ticker_panel.modulate.a = 1.0
	_ticker_timer = duration


func update_shootout_tracker(state: Dictionary, human_is_kicking: bool) -> void:
	if _shootout_strip == null:
		return
	var active: bool = bool(state.get("active", false))
	_shootout_strip.visible = active
	if not active:
		return
	var sd: bool = bool(state.get("is_sudden_death", false))
	_shootout_title.text = "SUDDEN DEATH" if sd else "PENALTY SHOOTOUT"
	_shootout_score_lbl.text = "%d - %d" % [int(state.get("home_score", 0)), int(state.get("away_score", 0))]
	_shootout_hint_lbl.text = "SHOOT: Aim + LMB" if human_is_kicking else "DEFEND GK: A / D (or Left/Right) + Space Dive"
	_sync_shootout_dots(_shootout_home_dots, state.get("home_results", []))
	_sync_shootout_dots(_shootout_away_dots, state.get("away_results", []))


func _sync_shootout_dots(container: HBoxContainer, results: Array) -> void:
	if container == null:
		return
	for c in container.get_children():
		c.queue_free()
	var total: int = maxi(5, results.size())
	for i: int in range(total):
		var dot := Label.new()
		dot.custom_minimum_size = Vector2(16, 18)
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.add_theme_font_size_override("font_size", 14)
		if i < results.size():
			var r: int = int(results[i])
			if r > 0:
				dot.text = "●"
				dot.add_theme_color_override("font_color", Color(0.20, 0.92, 0.42, 1.0))
			else:
				dot.text = "✕"
				dot.add_theme_color_override("font_color", Color(0.96, 0.24, 0.24, 1.0))
		else:
			dot.text = "○"
			dot.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72, 0.85))
		container.add_child(dot)
