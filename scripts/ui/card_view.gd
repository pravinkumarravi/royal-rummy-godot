class_name CardView
extends Control

signal card_tapped(card_view: CardView)

var card_data: Dictionary = {}
var face_up: bool = true
var is_selected: bool = false
var is_wild: bool = false

var _select_glow: Panel
var _card_tex: TextureRect
var _wild_badge: Label

static var _tex_cache: Dictionary = {}

func _init(p_size: Vector2 = Vector2(64, 94)) -> void:
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	_build_ui()
	_refresh_visuals()

func _build_ui() -> void:
	_select_glow = Panel.new()
	_select_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_select_glow.offset_left = -3
	_select_glow.offset_top = -3
	_select_glow.offset_right = 3
	_select_glow.offset_bottom = 3
	_select_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow_sb := StyleBoxFlat.new()
	glow_sb.bg_color = Color(0.98, 0.8, 0.08, 0.25)
	glow_sb.border_color = Color("#FACC15")
	glow_sb.set_border_width_all(2)
	glow_sb.set_corner_radius_all(10)
	glow_sb.shadow_color = Color(0.98, 0.8, 0.08, 0.55)
	glow_sb.shadow_size = 8
	_select_glow.add_theme_stylebox_override("panel", glow_sb)
	_select_glow.visible = false
	add_child(_select_glow)

	_card_tex = TextureRect.new()
	_card_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_tex)

	_wild_badge = Label.new()
	_wild_badge.text = "★"
	_wild_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wild_badge.offset_left = -20
	_wild_badge.offset_top = 2
	_wild_badge.offset_right = -4
	_wild_badge.offset_bottom = 20
	_wild_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wild_badge.add_theme_font_size_override("font_size", 14)
	_wild_badge.add_theme_color_override("font_color", Color("#D97706"))
	_wild_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wild_badge.visible = false
	add_child(_wild_badge)

func setup(p_card: Dictionary, p_face_up: bool = true, p_wild: bool = false) -> void:
	card_data = p_card
	face_up = p_face_up
	is_wild = p_wild
	if is_inside_tree():
		_refresh_visuals()

func set_selected(sel: bool) -> void:
	is_selected = sel
	if _select_glow:
		_select_glow.visible = sel and face_up
	position.y = -14.0 if sel else 0.0

func _get_card_texture(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		_tex_cache[path] = tex
		return tex
	return null

func _refresh_visuals() -> void:
	if _card_tex == null:
		return
	_select_glow.visible = is_selected and face_up

	if not face_up or card_data.is_empty():
		_card_tex.texture = _get_card_texture("res://assets/textures/cards/card_back.png")
		_wild_badge.visible = false
		return

	var is_joker: bool = card_data.get("is_printed_joker", false)
	var path: String
	if is_joker:
		path = "res://assets/textures/cards/joker.png"
	else:
		var suit: String = card_data.get("suit", "spades")
		var rank: int = card_data.get("rank", 1)
		path = "res://assets/textures/cards/%s_%d.png" % [suit, rank]

	_card_tex.texture = _get_card_texture(path)
	_wild_badge.visible = is_wild or is_joker

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		card_tapped.emit(self)
		accept_event()
