extends Control

var _table_badge: Label
var _status_lbl: Label
var _seat_slots: Array[PanelContainer] = []

var _table_id: String = ""
var _joined_players: Array = []
var _poll_timer: float = 0.0
var _starting: bool = false

func _ready() -> void:
	_build_ui()
	FirebaseService.table_joined.connect(_on_table_joined)
	FirebaseService.table_updated.connect(_on_table_updated)
	FirebaseService.request_failed.connect(_on_firebase_error)

	GameState.active_table_id = ""
	GameState.active_online_players.clear()
	_status_lbl.text = "Connecting to Firebase... Searching for %d-player %s table..." % [
		GameState.selected_player_count,
		"Indian Rummy" if GameState.selected_mode == "indian" else "Classic Rummy"
	]
	_render_seats()
	FirebaseService.find_or_create_table(GameState.selected_mode, GameState.selected_player_count, GameState.player_name)

func _process(delta: float) -> void:
	if _table_id.is_empty() or _starting:
		return
	_poll_timer += delta
	if _poll_timer >= 1.5:
		_poll_timer = 0.0
		FirebaseService.poll_table(_table_id)

func _on_table_joined(data: Dictionary) -> void:
	_table_id = str(data.get("id", ""))
	_joined_players = data.get("players", [GameState.player_name])
	GameState.active_table_id = _table_id
	var mode_str := "Indian Rummy" if GameState.selected_mode == "indian" else "Classic Rummy"
	_table_badge.text = "  Table #%s • %d-Player %s  " % [_table_id, GameState.selected_player_count, mode_str]
	_render_seats()
	_check_auto_start()

func _on_table_updated(data: Dictionary) -> void:
	_joined_players = data.get("players", _joined_players)
	_render_seats()
	_check_auto_start()

func _on_firebase_error(ctx: String, msg: String) -> void:
	_status_lbl.text = "Cloud sync notice (%s: %s) — You can still start with AI!" % [ctx, msg]

func _check_auto_start() -> void:
	var max_p := GameState.selected_player_count
	if _joined_players.size() >= max_p and not _starting:
		_starting = true
		_status_lbl.text = "%d / %d Players Joined — Starting match!" % [_joined_players.size(), max_p]
		AudioManager.play_sfx("meld_success")
		FirebaseService.mark_table_playing(_table_id)
		_launch_game_table()
	else:
		_status_lbl.text = "%d / %d Players Joined — Auto-starting when table is full..." % [_joined_players.size(), max_p]

func _launch_game_table() -> void:
	GameState.active_online_players.clear()
	for p in _joined_players:
		GameState.active_online_players.append(str(p))
	await get_tree().create_timer(0.8).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/game_table.tscn")

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UITheme.COL_BG_DARK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	if ResourceLoader.exists("res://assets/textures/felt_bg.png"):
		var felt := TextureRect.new()
		felt.texture = load("res://assets/textures/felt_bg.png")
		felt.set_anchors_preset(Control.PRESET_FULL_RECT)
		felt.stretch_mode = TextureRect.STRETCH_TILE
		felt.modulate = Color(1, 1, 1, 0.35)
		add_child(felt)

	var outer_frame := Panel.new()
	outer_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_frame.offset_left = 12
	outer_frame.offset_top = 12
	outer_frame.offset_right = -12
	outer_frame.offset_bottom = -12
	outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0, 0, 0, 0)
	frame_sb.border_color = Color(0.918, 0.702, 0.031, 0.3)
	frame_sb.set_border_width_all(1)
	frame_sb.set_corner_radius_all(16)
	outer_frame.add_theme_stylebox_override("panel", frame_sb)
	add_child(outer_frame)

	var root_margin := MarginContainer.new()
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 24)
	root_margin.add_theme_constant_override("margin_right", 24)
	root_margin.add_theme_constant_override("margin_top", 20)
	root_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(root_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 16)
	root_margin.add_child(root_vbox)

	# 1. TOP HEADER BAR
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 16, 1))
	root_vbox.add_child(header)

	var h_pad := MarginContainer.new()
	h_pad.add_theme_constant_override("margin_left", 18)
	h_pad.add_theme_constant_override("margin_right", 16)
	h_pad.add_theme_constant_override("margin_top", 10)
	h_pad.add_theme_constant_override("margin_bottom", 10)
	header.add_child(h_pad)

	var h_hbox := HBoxContainer.new()
	h_hbox.add_theme_constant_override("separation", 14)
	h_pad.add_child(h_hbox)

	var title_lbl := Label.new()
	title_lbl.text = "👑  MULTIPLAYER TABLE MATCHMAKING"
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	h_hbox.add_child(title_lbl)

	_table_badge = Label.new()
	var mode_str := "Indian Rummy" if GameState.selected_mode == "indian" else "Classic Rummy"
	_table_badge.text = "  Searching %d-Player %s...  " % [GameState.selected_player_count, mode_str]
	_table_badge.add_theme_font_size_override("font_size", 13)
	_table_badge.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	_table_badge.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.06, 0.22, 0.15, 0.9), UITheme.COL_GOLD_BORDER, 12))
	h_hbox.add_child(_table_badge)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_hbox.add_child(sp)

	var leave_btn := Button.new()
	leave_btn.text = "← Leave"
	leave_btn.custom_minimum_size = Vector2(104, 38)
	UITheme.apply_glass_button(leave_btn, false, 12)
	leave_btn.pressed.connect(_on_leave_pressed)
	h_hbox.add_child(leave_btn)

	# 2. CENTER OVAL TABLE STAGE
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(stage)

	var oval_table := Panel.new()
	oval_table.set_anchors_preset(Control.PRESET_CENTER)
	oval_table.offset_left = -330
	oval_table.offset_top = -170
	oval_table.offset_right = 330
	oval_table.offset_bottom = 170
	var oval_sb := StyleBoxFlat.new()
	oval_sb.bg_color = Color(0.04, 0.22, 0.14, 0.9)
	oval_sb.border_color = UITheme.COL_GOLD
	oval_sb.set_border_width_all(3)
	oval_sb.set_corner_radius_all(170)
	oval_sb.shadow_color = Color(0, 0, 0, 0.55)
	oval_sb.shadow_size = 18
	oval_table.add_theme_stylebox_override("panel", oval_sb)
	stage.add_child(oval_table)

	var center_crest := Label.new()
	center_crest.text = "👑\nROYAL\nRUMMY"
	center_crest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_crest.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_crest.set_anchors_preset(Control.PRESET_CENTER)
	center_crest.offset_left = -100
	center_crest.offset_top = -60
	center_crest.offset_right = 100
	center_crest.offset_bottom = 60
	center_crest.add_theme_font_size_override("font_size", 22)
	center_crest.add_theme_color_override("font_color", Color(0.918, 0.702, 0.031, 0.35))
	oval_table.add_child(center_crest)

	var seat_offsets := [
		Vector2(-95, 118),
		Vector2(-415, -45),
		Vector2(-95, -215),
		Vector2(225, -45),
	]
	for pos in seat_offsets:
		var slot := PanelContainer.new()
		slot.set_anchors_preset(Control.PRESET_CENTER)
		slot.offset_left = pos.x
		slot.offset_top = pos.y
		slot.offset_right = pos.x + 190
		slot.offset_bottom = pos.y + 94
		stage.add_child(slot)
		_seat_slots.append(slot)

	# 3. BOTTOM STATUS BAR
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 16, 1))
	root_vbox.add_child(bottom)

	var b_pad := MarginContainer.new()
	b_pad.add_theme_constant_override("margin_left", 20)
	b_pad.add_theme_constant_override("margin_right", 20)
	b_pad.add_theme_constant_override("margin_top", 10)
	b_pad.add_theme_constant_override("margin_bottom", 10)
	bottom.add_child(b_pad)

	var b_hbox := HBoxContainer.new()
	b_hbox.add_theme_constant_override("separation", 14)
	b_pad.add_child(b_hbox)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	b_hbox.add_child(_status_lbl)

	var start_now_btn := Button.new()
	start_now_btn.text = "Fill AI & Start →"
	start_now_btn.custom_minimum_size = Vector2(170, 42)
	UITheme.apply_gold_button(start_now_btn, 14)
	start_now_btn.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		if not _starting:
			_starting = true
			if not _table_id.is_empty():
				FirebaseService.mark_table_playing(_table_id)
			_launch_game_table()
	)
	b_hbox.add_child(start_now_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel Search"
	cancel_btn.custom_minimum_size = Vector2(140, 42)
	UITheme.apply_glass_button(cancel_btn, false, 14)
	cancel_btn.pressed.connect(_on_leave_pressed)
	b_hbox.add_child(cancel_btn)

func _on_leave_pressed() -> void:
	AudioManager.play_sfx("button_click")
	if not _table_id.is_empty():
		FirebaseService.leave_table(_table_id, GameState.player_name)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _render_seats() -> void:
	var count := GameState.selected_player_count
	for i in range(4):
		var slot := _seat_slots[i]
		slot.visible = (i < count)
		if not slot.visible:
			continue
		for child in slot.get_children():
			child.queue_free()

		var has_player := (i < _joined_players.size())
		var p_name: String = str(_joined_players[i]) if has_player else "Searching player..."
		var border_col := UITheme.COL_GOLD if i == 0 else (UITheme.COL_EMERALD if has_player else Color(0.918, 0.702, 0.031, 0.35))
		slot.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_MODAL, border_col, 16, 2 if i == 0 else 1))

		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 4)
		slot.add_child(v)

		var n := Label.new()
		n.text = ("👤 " if has_player else "⏳ ") + p_name
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.add_theme_font_size_override("font_size", 14)
		n.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT if i == 0 else UITheme.COL_TEXT_LIGHT)
		v.add_child(n)

		var st := Label.new()
		st.text = "  Joined ✓  " if has_player else "  Searching...  "
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		st.add_theme_font_size_override("font_size", 11)
		if not has_player:
			st.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
			st.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.3, 0.25, 0.05, 0.5), UITheme.COL_GOLD_BORDER, 10))
		else:
			st.add_theme_color_override("font_color", Color("#D1FAE5"))
			st.add_theme_stylebox_override("normal", UITheme.make_pill_style(Color(0.06, 0.45, 0.3, 0.85), Color("#34D399"), 10))
		v.add_child(st)
