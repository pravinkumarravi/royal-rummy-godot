extends Control

var _chips_lbl: Label
var _sound_btn: Button
var _btn_indian: Button
var _btn_classic: Button
var _player_btns: Dictionary = {}
var _diff_btns: Dictionary = {}
var _modal_layer: Control
var _modal_title: Label
var _modal_body: RichTextLabel
var _modal_action_btn: Button

func _ready() -> void:
	_build_ui()
	_refresh_selections()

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
		felt.modulate = Color(1, 1, 1, 0.32)
		add_child(felt)

	var main_margin := MarginContainer.new()
	main_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_margin.add_theme_constant_override("margin_left", 28)
	main_margin.add_theme_constant_override("margin_right", 28)
	main_margin.add_theme_constant_override("margin_top", 20)
	main_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(main_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	main_margin.add_child(root_vbox)

	# 1. Top Profile & Controls Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_bar)

	var profile_panel := PanelContainer.new()
	profile_panel.add_theme_stylebox_override("panel", UITheme.make_pill_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 26))
	top_bar.add_child(profile_panel)

	var prof_pad := MarginContainer.new()
	prof_pad.add_theme_constant_override("margin_left", 16)
	prof_pad.add_theme_constant_override("margin_right", 20)
	prof_pad.add_theme_constant_override("margin_top", 6)
	prof_pad.add_theme_constant_override("margin_bottom", 6)
	profile_panel.add_child(prof_pad)

	var prof_hbox := HBoxContainer.new()
	prof_hbox.add_theme_constant_override("separation", 12)
	prof_pad.add_child(prof_hbox)

	var avatar_lbl := Label.new()
	avatar_lbl.text = "👑"
	avatar_lbl.add_theme_font_size_override("font_size", 22)
	prof_hbox.add_child(avatar_lbl)

	var prof_txt := VBoxContainer.new()
	prof_txt.add_theme_constant_override("separation", 0)
	prof_hbox.add_child(prof_txt)

	var name_lbl := Label.new()
	name_lbl.text = GameState.player_name
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_LIGHT)
	prof_txt.add_child(name_lbl)

	_chips_lbl = Label.new()
	_chips_lbl.text = "🪙 %s" % _format_number(GameState.chips)
	_chips_lbl.add_theme_font_size_override("font_size", 13)
	_chips_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	prof_txt.add_child(_chips_lbl)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(top_spacer)

	var settings_btn := Button.new()
	settings_btn.text = "⚙"
	settings_btn.custom_minimum_size = Vector2(48, 48)
	settings_btn.add_theme_font_size_override("font_size", 20)
	UITheme.apply_glass_button(settings_btn, false, 24)
	settings_btn.pressed.connect(_on_settings_pressed)
	top_bar.add_child(settings_btn)

	_sound_btn = Button.new()
	_sound_btn.text = "🔊" if AudioManager.sfx_enabled else "🔇"
	_sound_btn.custom_minimum_size = Vector2(48, 48)
	_sound_btn.add_theme_font_size_override("font_size", 20)
	UITheme.apply_glass_button(_sound_btn, false, 24)
	_sound_btn.pressed.connect(_on_sound_toggle)
	top_bar.add_child(_sound_btn)

	# 2. Two-Column Main Landscape Content
	var mid_hbox := HBoxContainer.new()
	mid_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_hbox.add_theme_constant_override("separation", 36)
	root_vbox.add_child(mid_hbox)

	# Left: Regal Crest & Title
	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vbox.add_theme_constant_override("separation", 10)
	mid_hbox.add_child(left_vbox)

	if ResourceLoader.exists("res://assets/textures/crown_emblem.png"):
		var crown := TextureRect.new()
		crown.texture = load("res://assets/textures/crown_emblem.png")
		crown.custom_minimum_size = Vector2(150, 150)
		crown.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		left_vbox.add_child(crown)

	var title_lbl := Label.new()
	title_lbl.text = "ROYAL RUMMY"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 46)
	title_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	left_vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "13-CARD INDIAN & CLASSIC RUMMY"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	left_vbox.add_child(sub_lbl)

	# Right: Configuration Card
	var config_card := PanelContainer.new()
	config_card.custom_minimum_size = Vector2(540, 0)
	config_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_GLASS, UITheme.COL_GOLD_BORDER, 22, 1))
	mid_hbox.add_child(config_card)

	var card_pad := MarginContainer.new()
	card_pad.add_theme_constant_override("margin_left", 24)
	card_pad.add_theme_constant_override("margin_right", 24)
	card_pad.add_theme_constant_override("margin_top", 22)
	card_pad.add_theme_constant_override("margin_bottom", 22)
	config_card.add_child(card_pad)

	var cfg_vbox := VBoxContainer.new()
	cfg_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cfg_vbox.add_theme_constant_override("separation", 16)
	card_pad.add_child(cfg_vbox)

	# Mode Toggle
	var mode_hbox := HBoxContainer.new()
	mode_hbox.add_theme_constant_override("separation", 12)
	cfg_vbox.add_child(mode_hbox)

	_btn_indian = Button.new()
	_btn_indian.text = "Indian Rummy (13 Cards)"
	_btn_indian.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_indian.custom_minimum_size = Vector2(0, 50)
	_btn_indian.add_theme_font_size_override("font_size", 14)
	_btn_indian.pressed.connect(func(): _select_mode("indian"))
	mode_hbox.add_child(_btn_indian)

	_btn_classic = Button.new()
	_btn_classic.text = "Classic Rummy"
	_btn_classic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_classic.custom_minimum_size = Vector2(0, 50)
	_btn_classic.add_theme_font_size_override("font_size", 14)
	_btn_classic.pressed.connect(func(): _select_mode("classic"))
	mode_hbox.add_child(_btn_classic)

	# Opponents
	var opp_lbl := Label.new()
	opp_lbl.text = "SELECT OPPONENTS"
	opp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	opp_lbl.add_theme_font_size_override("font_size", 12)
	opp_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	cfg_vbox.add_child(opp_lbl)

	var opp_hbox := HBoxContainer.new()
	opp_hbox.add_theme_constant_override("separation", 12)
	cfg_vbox.add_child(opp_hbox)
	for count in [2, 3, 4]:
		var b := Button.new()
		b.text = "%d Players" % count
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func(): _select_players(count))
		opp_hbox.add_child(b)
		_player_btns[count] = b

	# Difficulty
	var diff_lbl := Label.new()
	diff_lbl.text = "DIFFICULTY"
	diff_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	diff_lbl.add_theme_font_size_override("font_size", 12)
	diff_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_CREAM)
	cfg_vbox.add_child(diff_lbl)

	var diff_hbox := HBoxContainer.new()
	diff_hbox.add_theme_constant_override("separation", 12)
	cfg_vbox.add_child(diff_hbox)
	for d in [["casual", "Casual"], ["pro", "Pro"], ["master", "Master"]]:
		var key: String = d[0]
		var label_txt: String = d[1]
		var b := Button.new()
		b.text = label_txt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func(): _select_difficulty(key))
		diff_hbox.add_child(b)
		_diff_btns[key] = b

	# Primary PLAY & MULTIPLAYER CTAs
	var cta_hbox := HBoxContainer.new()
	cta_hbox.add_theme_constant_override("separation", 12)
	cfg_vbox.add_child(cta_hbox)

	var play_btn := Button.new()
	play_btn.text = "PLAY SOLO"
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.custom_minimum_size = Vector2(0, 56)
	play_btn.add_theme_font_size_override("font_size", 17)
	UITheme.apply_emerald_button(play_btn, 26)
	play_btn.pressed.connect(_on_play_pressed)
	cta_hbox.add_child(play_btn)

	var mp_btn := Button.new()
	mp_btn.text = "JOIN ONLINE TABLE"
	mp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_btn.custom_minimum_size = Vector2(0, 56)
	mp_btn.add_theme_font_size_override("font_size", 17)
	UITheme.apply_gold_button(mp_btn, 26)
	mp_btn.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		get_tree().change_scene_to_file("res://scenes/multiplayer_lobby.tscn")
	)
	cta_hbox.add_child(mp_btn)

	# 3. Bottom Secondary Action Row
	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_hbox.add_theme_constant_override("separation", 16)
	root_vbox.add_child(bottom_hbox)

	for item in [["📖  How to Play", _on_how_to_play], ["🎁  Daily Bonus", _on_daily_bonus], ["🏆  Stats", _on_stats]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size = Vector2(210, 48)
		b.add_theme_font_size_override("font_size", 14)
		UITheme.apply_glass_button(b, false, 16)
		b.pressed.connect(item[1])
		bottom_hbox.add_child(b)

	_build_modal()

func _build_modal() -> void:
	_modal_layer = ColorRect.new()
	_modal_layer.color = Color(0, 0, 0, 0.72)
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.visible = false
	add_child(_modal_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -380
	panel.offset_top = -230
	panel.offset_right = 380
	panel.offset_bottom = 230
	panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.COL_PANEL_MODAL, UITheme.COL_GOLD, 22, 1))
	_modal_layer.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	pad.add_child(vbox)

	_modal_title = Label.new()
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_title.add_theme_font_size_override("font_size", 26)
	_modal_title.add_theme_color_override("font_color", UITheme.COL_GOLD_BRIGHT)
	vbox.add_child(_modal_title)

	_modal_body = RichTextLabel.new()
	_modal_body.bbcode_enabled = true
	_modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_font_size_override("normal_font_size", 15)
	_modal_body.add_theme_color_override("default_color", UITheme.COL_TEXT_LIGHT)
	vbox.add_child(_modal_body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	_modal_action_btn = Button.new()
	_modal_action_btn.custom_minimum_size = Vector2(220, 46)
	UITheme.apply_emerald_button(_modal_action_btn, 14)
	_modal_action_btn.visible = false
	btn_row.add_child(_modal_action_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(180, 46)
	UITheme.apply_gold_button(close_btn, 14)
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("button_click")
		_modal_layer.visible = false
	)
	btn_row.add_child(close_btn)

func _refresh_selections() -> void:
	UITheme.apply_glass_button(_btn_indian, GameState.selected_mode == "indian", 20)
	UITheme.apply_glass_button(_btn_classic, GameState.selected_mode == "classic", 20)
	for count in _player_btns:
		UITheme.apply_glass_button(_player_btns[count], GameState.selected_player_count == count, 18)
	for key in _diff_btns:
		UITheme.apply_glass_button(_diff_btns[key], GameState.selected_difficulty == key, 18)

func _select_mode(mode: String) -> void:
	AudioManager.play_sfx("button_click")
	GameState.selected_mode = mode
	_refresh_selections()

func _select_players(count: int) -> void:
	AudioManager.play_sfx("button_click")
	GameState.selected_player_count = count
	_refresh_selections()

func _select_difficulty(diff: String) -> void:
	AudioManager.play_sfx("button_click")
	GameState.selected_difficulty = diff
	_refresh_selections()

func _on_sound_toggle() -> void:
	AudioManager.set_sfx_enabled(not AudioManager.sfx_enabled)
	AudioManager.set_bgm_enabled(AudioManager.sfx_enabled)
	_sound_btn.text = "🔊" if AudioManager.sfx_enabled else "🔇"
	GameState.save_data()
	if AudioManager.sfx_enabled:
		AudioManager.play_sfx("button_click")

func _on_play_pressed() -> void:
	AudioManager.play_sfx("button_click")
	get_tree().change_scene_to_file("res://scenes/game_table.tscn")

func _on_settings_pressed() -> void:
	AudioManager.play_sfx("button_click")
	_modal_title.text = "SETTINGS & STATS"
	_modal_body.text = """[b]Audio & Preferences[/b]
• Sound Effects: [b]%s[/b]   |   Lounge Music: [b]%s[/b]
• Orientation: [b]16:9 Landscape[/b]   |   Finish Phase: [b]30s Arrange & Submit[/b]

[b]Player Stats (%s)[/b]
• Chips: [b]%s[/b]   |   Rounds Played: [b]%d[/b]   |   Rounds Won: [b]%d[/b]   |   Best Streak: [b]%d[/b]""" % [
		"ON" if AudioManager.sfx_enabled else "OFF",
		"ON" if AudioManager.bgm_enabled else "OFF",
		GameState.player_name,
		_format_number(GameState.chips),
		GameState.games_played,
		GameState.games_won,
		GameState.best_win_streak
	]
	_modal_action_btn.visible = true
	_modal_action_btn.text = "Toggle Music (%s)" % ("ON" if AudioManager.bgm_enabled else "OFF")
	for c in _modal_action_btn.pressed.get_connections():
		_modal_action_btn.pressed.disconnect(c.callable)
	_modal_action_btn.pressed.connect(func():
		AudioManager.set_bgm_enabled(not AudioManager.bgm_enabled)
		GameState.save_data()
		_on_settings_pressed()
	)
	_modal_layer.visible = true

func _on_how_to_play() -> void:
	AudioManager.play_sfx("button_click")
	_modal_title.text = "HOW TO PLAY"
	_modal_body.text = """[b]Indian Rummy (13 Cards)[/b]
• Form at least [b]2 sequences[/b], one of which must be a [b]Pure Sequence[/b] (e.g., 5♠ 6♠ 7♠, no jokers).
• Remaining cards can be impure sequences (jokers allowed) or sets (3–4 same rank, distinct suits).

[b]Classic Rummy[/b]
• Meld valid sets & sequences onto the table and empty your hand first.

[b]30-Second Arrange & Submit[/b]
• When any player declares/finishes, [b]all players get 30 seconds[/b] to arrange their groups and press [b]SUBMIT HAND[/b] to minimize deadwood points!"""
	_modal_action_btn.visible = false
	_modal_layer.visible = true

func _on_daily_bonus() -> void:
	AudioManager.play_sfx("button_click")
	_modal_title.text = "DAILY BONUS"
	if GameState.can_claim_daily_bonus():
		var reward := GameState.claim_daily_bonus()
		_chips_lbl.text = "🪙 %s" % _format_number(GameState.chips)
		AudioManager.play_sfx("win_fanfare")
		_modal_body.text = "[center]\n🎉 You claimed [b]+%d Chips[/b]!\n\nNew Balance: [b]%s Chips[/b][/center]" % [reward, _format_number(GameState.chips)]
	else:
		_modal_body.text = "[center]\nYou have already claimed today's bonus.\nCome back tomorrow for +1,500 Chips![/center]"
	_modal_action_btn.visible = false
	_modal_layer.visible = true

func _on_stats() -> void:
	AudioManager.play_sfx("button_click")
	_modal_title.text = "PLAYER STATS"
	var win_rate := 0.0
	if GameState.games_played > 0:
		win_rate = float(GameState.games_won) * 100.0 / float(GameState.games_played)
	_modal_body.text = """[center][b]%s[/b][/center]

• Total Chips: [b]%s[/b]
• Rounds Played: [b]%d[/b]
• Rounds Won: [b]%d[/b]
• Win Rate: [b]%.1f%%[/b]
• Best Win Streak: [b]%d[/b]""" % [
		GameState.player_name,
		_format_number(GameState.chips),
		GameState.games_played,
		GameState.games_won,
		win_rate,
		GameState.best_win_streak
	]
	_modal_action_btn.visible = false
	_modal_layer.visible = true

func _format_number(n: int) -> String:
	var s := str(n)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out
