extends Node

var sfx_enabled: bool = true
var bgm_enabled: bool = true

var _sfx_streams: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0

const SFX_FILES := {
	"card_draw": "res://assets/audio/card_draw.wav",
	"card_discard": "res://assets/audio/card_discard.wav",
	"card_shuffle": "res://assets/audio/card_shuffle.wav",
	"card_select": "res://assets/audio/card_select.wav",
	"button_click": "res://assets/audio/button_click.wav",
	"meld_success": "res://assets/audio/meld_success.wav",
	"win_fanfare": "res://assets/audio/win_fanfare.wav",
	"lose_chime": "res://assets/audio/lose_chime.wav",
	"timer_tick": "res://assets/audio/timer_tick.wav",
	"timer_urgent": "res://assets/audio/timer_urgent.wav",
	"submit_confirm": "res://assets/audio/submit_confirm.wav",
}

func _ready() -> void:
	# Pool of SFX players so rapid card sounds never cut each other off
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_sfx_players.append(p)

	for key in SFX_FILES:
		var path: String = SFX_FILES[key]
		if ResourceLoader.exists(path):
			_sfx_streams[key] = load(path)

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = &"Master"
	_bgm_player.volume_db = -10.0
	add_child(_bgm_player)

	var bgm_path := "res://assets/audio/bgm_lounge.wav"
	if ResourceLoader.exists(bgm_path):
		var stream := load(bgm_path)
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = int(stream.get_length() * stream.mix_rate)
		_bgm_player.stream = stream
		_bgm_player.finished.connect(_on_bgm_finished)
		if bgm_enabled:
			_bgm_player.play()

func _on_bgm_finished() -> void:
	if bgm_enabled and _bgm_player.stream != null:
		_bgm_player.play()

func play_sfx(name: String, volume_db: float = 0.0) -> void:
	if not sfx_enabled:
		return
	if not _sfx_streams.has(name):
		return
	var p := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = _sfx_streams[name]
	p.volume_db = volume_db
	p.play()

func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled

func set_bgm_enabled(enabled: bool) -> void:
	bgm_enabled = enabled
	if _bgm_player == null:
		return
	if bgm_enabled:
		if not _bgm_player.playing and _bgm_player.stream != null:
			_bgm_player.play()
	else:
		_bgm_player.stop()
