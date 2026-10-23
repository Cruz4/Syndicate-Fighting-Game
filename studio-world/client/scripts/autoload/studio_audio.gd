extends Node
## Phase 3: hallway bleed + in-room level from host studio state (simulated until real DAW tap).

signal bleed_level_changed(level: float)

var playing := false
var recording := false
var rms := 0.0

var _player_grid := Vector2i(4, 4)
var _admitted := true
var _is_owner := false
var _door_grid := Vector2i(9, 3)
var _bleed := 0.0
var _phase := 0.0

var _player: AudioStreamPlayer
var _gen: AudioStreamGenerator
var _playback: AudioStreamGeneratorPlayback

func _ready() -> void:
	_gen = AudioStreamGenerator.new()
	_gen.mix_rate = 44100
	_gen.buffer_length = 0.08
	_player = AudioStreamPlayer.new()
	_player.bus = &"Master"
	_player.stream = _gen
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback

	BridgeClient.studio_meter.connect(_on_local_meter)
	NetworkClient.studio_audio.connect(_on_remote_studio_audio)
	set_process(true)

func bind_avatar(grid: Vector2i, admitted: bool, is_owner: bool) -> void:
	_player_grid = grid
	_admitted = admitted
	_is_owner = is_owner

func update_grid(grid: Vector2i) -> void:
	_player_grid = grid
	_recompute_bleed()

func _on_local_meter(state: Dictionary) -> void:
	if not NetworkClient.is_owner():
		return
	playing = bool(state.get("playing", false))
	recording = bool(state.get("recording", false))
	rms = float(state.get("rms", 0.0))
	NetworkClient.send_studio_audio(playing, rms, recording)
	_recompute_bleed()

func _on_remote_studio_audio(state: Dictionary) -> void:
	if NetworkClient.is_owner():
		return
	playing = bool(state.get("playing", false))
	recording = bool(state.get("recording", false))
	rms = float(state.get("rms", 0.0))
	_recompute_bleed()

func _recompute_bleed() -> void:
	if not playing or rms <= 0.001:
		_bleed = 0.0
		bleed_level_changed.emit(_bleed)
		return
	var door := _door_grid
	var d := Vector2(_player_grid - door).length()
	var hall := clampf(1.0 - d / 4.5, 0.0, 1.0)
	var inside := _admitted or _is_owner
	var room_gain := 1.0 if inside and _player_grid.x < 7 else hall * 0.55
	if recording and not inside:
		room_gain *= 0.35
	_bleed = room_gain * clampf(rms * 2.2, 0.0, 1.0)
	bleed_level_changed.emit(_bleed)

func _process(delta: float) -> void:
	if _playback == null:
		return
	_recompute_bleed()
	if _bleed <= 0.001:
		return
	_phase += delta
	var to_fill := _playback.get_frames_available()
	if to_fill <= 0:
		return
	var hz := 55.0 + rms * 80.0
	var inc := hz / _gen.mix_rate * TAU
	for i in to_fill:
		var s := sin(_phase) * _bleed * 0.12
		_phase += inc
		if recording:
			s += sin(_phase * 2.7) * _bleed * 0.04
		_playback.push_frame(Vector2(s, s * 0.85))
