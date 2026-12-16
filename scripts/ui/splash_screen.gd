extends Control

var _progress_bar: ProgressBar
var _status_lbl: Label

func _ready() -> void:
	_build_ui()
	_animate_loading()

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

	# Gold hairline outer frame
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 18
	frame.offset_top = 18
	frame.offset_right = -18
	frame.offset_bottom = -18
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0, 0, 0, 0)
	frame_sb.border_color = Color(0.918, 0.702, 0.031, 0.34)
	frame_sb.set_border_width_all(1)
	frame_sb.set_corner_radius_all(16)
	frame.add_theme_stylebox_override("panel", frame_sb)
	add_child(frame)

	# Centerpiece
	var center_vbox := VBoxContainer.new()
	center_vbox.set_anchors_preset(Control.PRESET_CENTER)
	center_vbox.offset_left = -300
	center_vbox.offset_top = -250
	center_vbox.offset_right = 300
	center_vbox.offset_bottom = 140
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.add_theme_constant_override("separation", 12)
	add_child(center_vbox)

	var emblem_stage := Control.new()
	emblem_stage.custom_minimum_size = Vector2(320, 230)
	emblem_stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_vbox.add_child(emblem_stage)

	var fan_angles := [-24.0, -12.0, 0.0, 12.0, 24.0]
	for i in range(fan_angles.size()):
		var is_center := (i == 2)
		var card := CardView.new(Vector2(82, 118))
		card.pivot_offset = Vector2(41, 118)
		card.position = Vector2(119, 96)
		card.rotation_degrees = fan_angles[i]
		emblem_stage.add_child(card)
		if is_center:
			card.setup({"suit": "spades", "rank": 1, "is_printed_joker": false}, true, false)
		else:
			card.setup({}, false, false)

	if ResourceLoader.exists("res://assets/textures/crown_emblem.png"):
		var crown := TextureRect.new()
		crown.texture = load("res://assets/textures/crown_emblem.png")
		crown.custom_minimum_size = Vector2(104, 104)
		crown.size = Vector2(104, 104)
		crown.position = Vector2(108, 4)
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem_stage.add_child(crown)

	var title := Label.new()
	title.text = "ROYAL RUMMY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color("#FACC15"))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	title.add_theme_constant_override("shadow_offset_y", 3)
	center_vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "13-CARD INDIAN & CLASSIC RUMMY"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	center_vbox.add_child(subtitle)

	# Bottom loading bar
	var bottom_vbox := VBoxContainer.new()
	bottom_vbox.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_vbox.offset_left = -220
	bottom_vbox.offset_top = -138
	bottom_vbox.offset_right = 220
	bottom_vbox.offset_bottom = -28
	bottom_vbox.add_theme_constant_override("separation", 10)
	add_child(bottom_vbox)

	_status_lbl = Label.new()
	_status_lbl.text = "Shuffling deck..."
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 15)
	_status_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	bottom_vbox.add_child(_status_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 16)
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.03, 0.12, 0.08, 0.9)
	bar_bg.border_color = UITheme.COL_GOLD_BORDER
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(999)

	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("#F59E0B")
	bar_fill.set_corner_radius_all(999)

	_progress_bar.add_theme_stylebox_override("background", bar_bg)
	_progress_bar.add_theme_stylebox_override("fill", bar_fill)
	bottom_vbox.add_child(_progress_bar)

	var ver := Label.new()
	ver.text = "v1.0.0"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.8, 0.85, 0.8, 0.55))
	bottom_vbox.add_child(ver)

func _animate_loading() -> void:
	AudioManager.play_sfx("card_shuffle", -4.0)
	var tw := create_tween()
	tw.tween_property(_progress_bar, "value", 100.0, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		_status_lbl.text = "Ready!"
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
